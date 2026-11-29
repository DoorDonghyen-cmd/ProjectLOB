"""Audit v1 mobile/PC combat exports as observed receipts, without simulating combat."""
from pathlib import Path
from collections import Counter
import argparse
import hashlib
import json
import statistics


def events(detail):
    result = list(detail.get('advance_events', []))
    for key in ['forced_cooling', 'forced_reload']:
        result += detail.get(key, {}).get('advance_events', [])
    return result


def family(card):
    # This export has ordinary/growth/profile suffixes. Keep the original ID in receipts.
    for prefix in ['basic', 'pierce', 'precise', 'bore', 'arc', 'bypass', 'vent', 'cool', 'charge', 'disrupt']:
        if card == prefix or card.startswith(prefix + '_'):
            return prefix
    return card


def normal_target(row):
    return 0 <= int(row.get('target', -1)) < 10000 and not row.get('wreckage_hit') and not row.get('intercept', False)


def analyze(doc):
    errors, battles, skipped = [], [], []
    for ix, action in enumerate(doc['actions']):
        if action['action'] == 'encounter' and 'region' in action.get('detail', {}):
            battles.append(dict(index=len(battles)+1, action_index=ix, start_turn=action['turn'], meta=action['detail'], actions=[]))
        elif battles:
            battles[-1]['actions'].append(action)
        else:
            skipped.append(ix)
    all_shots, shield_receipts = [], []
    for battle in battles:
        meta = battle['meta']
        clip, remaining, heat_cools, counts = [], [], [], Counter()
        direct, secondary, burn, excess, delivered = 0, Counter(), 0, 0, 0
        factors, engines, fired_ids = Counter(), Counter(), Counter()
        positions = [e['distance'] for e in meta['opening'] if e['hp'] > 0]
        state = {i: dict(e) for i, e in enumerate(meta['opening'])}
        previous_turn = battle['start_turn']
        costs = Counter()
        launches, intercepts, after_shield_receipts = 0, 0, []
        for offset, action in enumerate(battle['actions']):
            detail = action.get('detail', {})
            kind = action['action']
            elapsed = action['turn'] - previous_turn
            if elapsed < 0: errors.append(f'Nonmonotonic turn at battle{battle["index"]}/{offset}')
            costs[kind] += elapsed
            previous_turn = action['turn']
            counts[kind] += 1
            if kind == 'load':
                clip = list(detail.get('load_order', []))
            elif kind == 'reload':
                remaining.append(len(clip))
                counts['emergency'] += int(detail.get('emergency', False))
                clip = []
            elif kind == 'cool':
                heat_cools.append(detail.get('heat_before'))
            elif kind == 'eject':
                for position in sorted(detail.get('positions', []), reverse=True):
                    if position < len(clip): clip.pop(position)
            elif kind == 'fire':
                counts['forced_cooling'] += bool(detail.get('forced_cooling'))
                counts['forced_reload'] += bool(detail.get('forced_reload'))
                for shot in detail.get('results', []):
                    if not clip or clip[0] != shot['id']:
                        errors.append(f'Load/fire order mismatch battle{battle["index"]} turn{action["turn"]}')
                    if clip: clip.pop(0)
                    fired_ids[shot['id']] += 1
                    factors[str(shot.get('part_factor', 1))] += 1
                    engines[str(shot.get('engine_percent', 100))] += 1
                    intercepts += bool(shot.get('intercept', False))
                    math = shot.get('math', {})
                    receipt = dict(battle=battle['index'], region=meta['region'], floor=meta['floor'], turn=action['turn'], shot=shot)
                    all_shots.append(receipt)
                    if normal_target(shot):
                        direct += shot.get('damage', 0)
                        if math:
                            delivered += math.get('delivered', 0)
                            excess += max(0, math.get('delivered', 0) - math.get('hp_before', 0))
                        target = int(shot['target'])
                        if target in state:
                            state[target]['hp'] = shot.get('hp', state[target]['hp'])
                            if 'barrier' in shot: state[target]['barrier'] = shot['barrier']
                    for hit in shot.get('secondary', []):
                        intercepts += bool(hit.get('intercept', False))
                        if not normal_target(hit): continue
                        secondary[hit['kind']] += hit.get('damage', 0)
                        target = int(hit['target'])
                        if hit['kind'] == 'arc' and hit.get('damage', 0) > 0:
                            post = detail.get('firing_enemies', [])
                            before_shield = state.get(target, {}).get('barrier')
                            post_shield = post[target].get('barrier', 0) if target < len(post) else None
                            if before_shield is not None and before_shield > 0:
                                shield_receipts.append(dict(region=meta['region'], floor=meta['floor'], turn=action['turn'],
                                    id=shot['id'], primary_blocked=shot.get('blocked_hits', 0), target=target,
                                    name=state[target].get('name'), barrier_before=before_shield, barrier_after=post_shield,
                                    damage=hit['damage'], hp_after=hit.get('hp'), action_index=battle['action_index']+offset+1))
                            if post_shield is not None and post_shield > 0:
                                after_shield_receipts.append(receipt['turn'])
                        if target in state:
                            state[target]['hp'] = hit.get('hp', state[target]['hp'])
                            if 'barrier' in hit: state[target]['barrier'] = hit['barrier']
            for event in events(detail):
                target = int(event.get('target', -1))
                if event['kind'] in ['move', 'pull'] and 'to' in event and 0 <= target < 10000:
                    positions.append(event['to'])
                launches += event['kind'] == 'projectile_launch'
                if event['kind'] == 'burn' and 0 <= target < 10000:
                    burn += event.get('damage', 0)
                if target in state:
                    for key in ['hp', 'barrier']:
                        if key in event: state[target][key] = event[key]
                    if 'to' in event: state[target]['distance'] = event['to']
            if 'firing_enemies' in detail:
                state = {i: dict(e) for i, e in enumerate(detail['firing_enemies'])}
                positions += [e['distance'] for e in state.values() if e['hp'] > 0]
        health = sum(e['max_hp'] for e in meta['opening'] + meta.get('reinforcements', []))
        applied = direct + sum(secondary.values()) + burn
        if applied != health: errors.append(f'Enemy HP/damage ledger mismatch battle{battle["index"]}: {applied}/{health}')
        battle.update(shots=sum(fired_ids.values()), turns=previous_turn-battle['start_turn'], outcome=battle['actions'][-1]['detail'].get('phase'),
                      counts=dict(counts), elapsed_by_action=dict(costs), min_distance=min(positions),
                      reload_remaining=remaining, cool_heat=heat_cools, fired_ids=dict(fired_ids),
                      opening_capacity=len(next(a['detail']['load_order'] for a in battle['actions'] if a['action']=='load')),
                      health=health, direct_damage=direct, secondary_damage=dict(secondary), burn_damage=burn,
                      delivered=delivered, excess=excess, factors=dict(factors), engines=dict(engines),
                      launches=launches, intercepts=intercepts, arc_post_shield_hits=len(after_shield_receipts))
    regions = []
    for region in range(1, 7):
        group = [b for b in battles if b['meta']['region'] == region]
        if not group: continue
        boss = next(b for b in group if b['meta']['rank']=='boss')
        cols = ['shots','turns','health','direct_damage','burn_damage','delivered','excess','launches','intercepts','arc_post_shield_hits']
        sums = {key:sum(b[key] for b in group) for key in cols}
        for name in ['counts','secondary_damage','factors','engines']:
            total = Counter()
            for b in group: total.update(b[name])
            sums[name] = dict(total)
        sums.update(region=region,battles=len(group),mean_turns=statistics.mean(b['turns'] for b in group),
                    mean_shots=statistics.mean(b['shots'] for b in group),min_distance=min(b['min_distance'] for b in group),
                    reload_early=sum(n>0 for b in group for n in b['reload_remaining']),
                    reload_remaining=[n for b in group for n in b['reload_remaining']],
                    boss=dict(name=boss['meta']['name'],shots=boss['shots'],turns=boss['turns'],min_distance=boss['min_distance'],
                              hp=boss['meta']['opening'][0]['max_hp'],index=boss['index']))
        regions.append(sums)
    transitions = []
    previous_deck, previous_parts = Counter(), []
    for b in battles:
        meta=b['meta']; current=Counter(meta['deck']); delta=current.copy();delta.subtract(previous_deck)
        transitions.append(dict(region=meta['region'],floor=meta['floor'],deck=dict(current),deck_size=sum(current.values()),
                                arc_copies=sum(v for k,v in current.items() if family(k)=='arc'),
                                growth2_arc=sum(v for k,v in current.items() if family(k)=='arc' and k.endswith('_g2')),
                                delta={k:v for k,v in delta.items() if v},parts=meta['parts'],part_upgrades=meta['part_upgrades'],
                                mastery=meta['mastery'],parts_changed=meta['parts']!=previous_parts))
        previous_deck,previous_parts=current,meta['parts']
    for key, observed in [('shots',len(all_shots)),('turns',sum(b['turns'] for b in battles)),('reloads',sum(b['counts'].get('reload',0) for b in battles))]:
        if doc['combat'][key] != observed: errors.append(f'Export counter mismatch {key}')
    if any(b['outcome']!='reward' for b in battles): errors.append('Non-victory encounter present; classify separately')
    export_delta=Counter(doc['combat']['deck']);export_delta.subtract(Counter(battles[-1]['meta']['deck']))
    return dict(audit_errors=errors,run=doc['run'],rules=doc['rules'],game_version=doc.get('game_version'),
                exported_utc=doc['exported_utc'],skipped_bootstrap_actions=skipped,battles=battles,regions=regions,
                transitions=transitions,shots=all_shots,arc_through_shield=shield_receipts,
                final_battle_deck=battles[-1]['meta']['deck'],export_deck=doc['combat']['deck'],
                post_final_deck_delta={k:v for k,v in export_delta.items() if v})


def plot(result, out):
    import matplotlib
    matplotlib.use('Agg')
    import matplotlib.pyplot as plt
    from matplotlib.font_manager import FontProperties
    font = FontProperties(fname='C:/Windows/Fonts/malgun.ttf')
    plt.rcParams['font.family']=font.get_name()
    plt.rcParams['axes.unicode_minus']=False
    regions=result['regions'];xs=[r['region'] for r in regions]
    fig,ax=plt.subplots(1,2,figsize=(12,4.3),layout='constrained')
    colors=['#738189','#b16c44','#8c7378','#c0914d','#7b8792','#626f7d']
    bars=ax[0].bar(xs,[r['boss']['turns'] for r in regions],color=colors,width=.58)
    ax[0].bar_label(bars,padding=4)
    ax[0].set(title='구역별 보스전 소요 행동',xlabel='구역',ylabel='적 행동',xticks=xs,ylim=(0,38))
    ax[0].axvline(3.5,color='#bbb',linestyle=':',linewidth=1)
    ax[0].text(4.85,29.5,'4구역 관문부터 돌파 구동핵 관측',ha='center',fontsize=9)
    bars=ax[1].bar(xs,[r['min_distance'] for r in regions],color=colors,width=.58)
    ax[1].bar_label(bars,padding=4)
    ax[1].set(title='구역에서 관측된 최소 적 거리',xlabel='구역',ylabel='거리 (m)',xticks=xs,ylim=(0,25))
    ax[1].text(3.5,23,'이동·당김·생존 적 기록 기준 / 전투 중 최솟값',ha='center',fontsize=9)
    for a in ax:
        a.spines[['top','right']].set_visible(False);a.grid(axis='y',alpha=.16);a.set_axisbelow(True)
    fig.suptitle('스파이크 실제 플레이 · 시드 394886 · 승천 1 · 31전투',fontweight='bold')
    fig.savefig(out/'progression.png',dpi=170)
    plt.close(fig)


def main():
    p=argparse.ArgumentParser();p.add_argument('input',type=Path);p.add_argument('--out',required=True,type=Path);args=p.parse_args()
    raw=args.input.read_bytes();doc=json.loads(raw.decode('utf-8-sig'))
    if doc.get('format')!='orvask_combat_log' or doc.get('version')!=1:raise SystemExit('Unsupported export format')
    result=analyze(doc);result['source']=dict(path=str(args.input),sha256=hashlib.sha256(raw).hexdigest(),bytes=len(raw))
    args.out.mkdir(parents=True,exist_ok=True)
    (args.out/'summary.json').write_text(json.dumps(result,ensure_ascii=False,indent=2)+'\n',encoding='utf-8')
    # Preserve the attachment exactly, including formatting, for reproducible audit.
    (args.out/'source.json').write_bytes(raw)
    lines=['| 구역 | 전투 | 평균 발수 | 평균 적 행동 | 냉각 / 교체 / 강제냉각 | 최소 거리 | 보스 발수 / 행동 |','|---|---:|---:|---:|---:|---:|---:|']
    for r in result['regions']:
        c=r['counts'];lines.append(f'| {r["region"]} | {r["battles"]} | {r["mean_shots"]:.1f} | {r["mean_turns"]:.1f} | {c.get("cool",0)} / {c.get("reload",0)} / {c.get("forced_cooling",0)} | {r["min_distance"]} | {r["boss"]["shots"]} / {r["boss"]["turns"]} |')
    (args.out/'table.md').write_text('\n'.join(lines)+'\n',encoding='utf-8')
    plot(result,args.out)
    print('audit_errors',result['audit_errors']);print('\n'.join(lines))
    print('shield bypass receipts',len(result['arc_through_shield']))
    if result['audit_errors']:raise SystemExit(1)


if __name__=='__main__':main()
