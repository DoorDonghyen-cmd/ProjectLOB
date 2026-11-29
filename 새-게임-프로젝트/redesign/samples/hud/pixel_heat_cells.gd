@tool
extends Control
## One cell per actual heat unit. Forecast data remains owned by the model.
@export var limit: int=12:
 set(value):limit=maxi(1,value);queue_redraw()
@export var current: int=0:
 set(value):current=value;queue_redraw()
@export var peak: int=5:
 set(value):peak=value;queue_redraw()
@export var danger: bool=false:
 set(value):danger=value;queue_redraw()

func _ready()->void:resized.connect(queue_redraw)
func display(heat: int,maximum: int,forecast: int,warning: bool)->void:
 current=heat;limit=maximum;peak=forecast;danger=warning

## 2026-11-22 (user: "여유 7 … 시각적으로 확 인지가 되지 않아"): free cells read as room (dim teal), the
## last cell is the overheat cell (red frame), so the free cells before it are the "과열까지 N" count.
func _draw()->void:
 var columns: int=floori(size.x/2.0)
 for i in range(limit):
  var x: int=floori(float(i)*columns/limit)*2
  var right: int=floori(float(i+1)*columns/limit)*2-2
  var w: int=maxi(2,right-x)
  var h: int=floori(size.y/2.0)*2
  var overheat_cell: bool=i==limit-1
  draw_rect(Rect2(x,0,w,h),Color("02100f"))
  if i<current:
   draw_rect(Rect2(x,0,w,h),Color("ff6f61") if danger else Color("ff9a6a"))
  elif i<peak:
   draw_rect(Rect2(x,0,w,h),Color(0.953,0.812,0.451,0.55))
  elif not overheat_cell:
   draw_rect(Rect2(x,0,w,h),Color("1f5a50"))
  if overheat_cell and i>=current:
   draw_rect(Rect2(x,0,w,h),Color("ff5a4a"),false,2.0)
