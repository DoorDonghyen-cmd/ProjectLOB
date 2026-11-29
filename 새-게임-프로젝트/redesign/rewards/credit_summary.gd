extends Control

const Row = preload("res://redesign/rewards/credit_summary_row.tscn")
const CREDIT := Color("ead6a6")
const DEDUCTION := Color("efa585")

var host
var payout: Dictionary

func configure(screen, receipt: Dictionary) -> void:
	host = screen
	payout = receipt

func _ready() -> void:
	%Backdrop.present(host.campaign)
	%Total.text = "+%d Cr" % int(payout.total)
	%Balance.text = "보유 %d Cr" % int(host.campaign.s.credits)
	_add_row("Victory", "승리 보상", "", int(payout.base))
	if payout.emergency:
		_add_row("Resupply", "비상 보급", "%d회" % int(payout.emergency_count), -int(payout.deduction))
	else:
		_add_row("Efficiency", "탄약 절약", "소모 %d발 / 기준 %d발" % [payout.used, payout.target], int(payout.efficiency))
	if int(payout.intercept) > 0:
		_add_row("Intercept", "첫 요격", "", int(payout.intercept))
	if int(payout.route) > 0:
		_add_row("Route", "환기구 보상", "", int(payout.route))
	%Skip.pressed.connect(_continue)
	host._focus_control.call_deferred(%Skip)

func _add_row(id: String, title: String, detail: String, amount: int) -> void:
	var row := Row.instantiate()
	row.name = id + "Credit"
	row.get_node("Caption").text = title
	row.get_node("Detail").text = detail
	var value := row.get_node("Amount") as Label
	value.text = "−%d Cr" % -amount if amount < 0 else "+%d Cr" % amount if amount > 0 else "0 Cr"
	if amount != 0: value.add_theme_color_override("font_color", DEDUCTION if amount < 0 else CREDIT)
	%Rows.add_child(row)

func _continue() -> void:
	if host._campaign_action("reward", "skip"): %Skip.disabled = true
