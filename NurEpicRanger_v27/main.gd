extends Node3D
var fighters:Array[Node3D]=[]
var rigs:Array=[]
var gait=[0.0,0.0]
var velocity=[Vector3.ZERO,Vector3.ZERO]
var reaction=[0.0,0.0]
var arms:Array=[]
var legs:Array=[]
var hp=[100.0,100.0]
var energy=100.0
var clock=120.0
var round_no=1
var wins=[0,0]
var active=false
var paused=false
var selected=0
var cooldown=[0.0,0.0]
var anim=[0.0,0.0]
var kind=[0,0]
var first_person=false
var guard=false
var guard_blend=[0.0,0.0]
var enemy_guard=0.0
var impact_done=[false,false]
var previous_fists=[{},{}]
var dodge=0.0
var ui:CanvasLayer
var panel:Control
var status:Label
var camera:Camera3D
var music:AudioStreamPlayer
var fx:AudioStreamPlayer
var rng=RandomNumberGenerator.new()
func mat(c:Color,metal:float=0.0)->StandardMaterial3D:
 var m=StandardMaterial3D.new()
 m.albedo_color=c
 m.metallic=metal
 m.roughness=0.55
 return m
func part(p:Node3D,pos:Vector3,size:Vector3,c:Color,shape:int=0,metal:float=0.0)->MeshInstance3D:
 var n=MeshInstance3D.new()
 if shape==1:
  var s=SphereMesh.new()
  s.radius=0.5
  s.height=1.0
  n.mesh=s
 elif shape==2:
  var s=CylinderMesh.new()
  s.top_radius=0.5
  s.bottom_radius=0.5
  s.height=1.0
  n.mesh=s
 else:
  n.mesh=BoxMesh.new()
 n.material_override=mat(c,metal)
 p.add_child(n)
 n.position=pos
 n.scale=size
 return n
func pivot(p:Node3D,pos:Vector3)->Node3D:
 var n=Node3D.new()
 p.add_child(n)
 n.position=pos
 return n
func robot(id:int)->Node3D:
 var r=pivot(self,Vector3.ZERO)
 var scene=load("res://models/atom/atom.fbx" if id==0 else "res://models/midas/midas.fbx") as PackedScene
 var model=scene.instantiate() as Node3D
 r.add_child(model)
 var bounds=AABB()
 var first=true
 for item in model.find_children("*","MeshInstance3D",true,false):
  var mesh=item as MeshInstance3D
  var box= r.global_transform.affine_inverse()*mesh.global_transform*mesh.get_aabb()
  bounds=box if first else bounds.merge(box)
  first=false
  if id==0:
   var m=mat(Color.WHITE,.35)
   m.albedo_texture=load("res://models/atom/AtAqAmBlt.png")
   mesh.material_override=m
 for item in model.find_children("*","Light3D",true,false):
  item.hide()
 var factor=(2.4 if id==0 else 2.5)/maxf(bounds.size.y,.001)
 model.scale*=factor
 model.position-=Vector3(bounds.get_center().x,bounds.position.y,bounds.get_center().z)*factor
 var skeletons=model.find_children("*","Skeleton3D",true,false)
 rigs.append(skeletons[0] if not skeletons.is_empty() else null)
 for a in model.find_children("*","AnimationPlayer",true,false):
  a.stop()
 arms.append([])
 legs.append([])
 return r
func bone_id(sk:Skeleton3D,names:Array)->int:
 for b in range(sk.get_bone_count()):
  var n=sk.get_bone_name(b).to_lower().replace("_", "").replace(" ", "")
  for alias in names:
   if n.ends_with(alias): return b
 return -1
func aim_bone(i:int,names:Array,child_names:Array,direction:Vector3,weight:float=1.0):
 var sk=rigs[i] as Skeleton3D
 if sk==null: return
 var b=bone_id(sk,names)
 var c=bone_id(sk,child_names)
 if b<0 or c<0: return
 sk.force_update_all_bone_transforms()
 var g=sk.get_bone_global_pose(b)
 var current=(sk.get_bone_global_pose(c).origin-g.origin).normalized()
 var desired=(sk.global_transform.basis.inverse()*fighters[i].global_transform.basis*direction).normalized()
 if current.length_squared()<.001 or desired.length_squared()<.001: return
 var q=Quaternion(current,desired)
 var parent=sk.get_bone_parent(b)
 var pb=Basis.IDENTITY if parent<0 else sk.get_bone_global_pose(parent).basis.orthonormalized()
 var local=pb.inverse()*Basis(q)*pb
 var target=local.get_rotation_quaternion()*sk.get_bone_pose_rotation(b)
 sk.set_bone_pose_rotation(b,sk.get_bone_pose_rotation(b).slerp(target,weight))
func duration(i:int)->float:
 return [0.52,0.76,0.88,1.42][kind[i]]
func pose(i:int,dt:float):
 var sk=rigs[i] as Skeleton3D
 if sk==null: return
 sk.reset_bone_poses()
 var speed:float=velocity[i].length()
 gait[i]+=dt*speed*5.0
 var stride:float=sin(gait[i])*minf(speed/1.8,1.0)
 var progress:float=clampf(1.0-anim[i]/duration(i),0,1)
 var punch:float=0.0
 if anim[i]>0:
  punch=smoothstep(.16,.48,progress)*(1.0-smoothstep(.56,.94,progress))
 var left:float=punch if kind[i]==0 or (kind[i]==3 and progress<.5) else 0.0
 var right:float=punch if kind[i]==1 or kind[i]==2 or (kind[i]==3 and progress>=.5) else 0.0
 var block_target:float=1.0 if (guard if i==selected else enemy_guard>0) else 0.0
 guard_blend[i]=move_toward(guard_blend[i],block_target,dt*7.0)
 var g:float=guard_blend[i]
 aim_bone(i,["leftupleg","lthigh"],["leftleg","lcalf","lshin"],Vector3(0,-1,stride*.42))
 aim_bone(i,["rightupleg","rthigh"],["rightleg","rcalf","rshin"],Vector3(0,-1,-stride*.42))
 aim_bone(i,["leftleg","lcalf","lshin"],["leftfoot","lfoot"],Vector3(0,-1,-.15-maxf(0,-stride)*.6))
 aim_bone(i,["rightleg","rcalf","rshin"],["rightfoot","rfoot"],Vector3(0,-1,-.15-maxf(0,stride)*.6))
 for side in [-1,1]:
  var is_left:bool=side==-1
  var power:float=left if is_left else right
  var upper:Array=["leftarm","lupperarm"] if is_left else ["rightarm","rupperarm"]
  var fore:Array=["leftforearm","lforearm"] if is_left else ["rightforearm","rforearm"]
  var hand:Array=["lefthand","lhand"] if is_left else ["righthand","rhand"]
  var u=Vector3(side*.24,-.65+g*.65,.55).lerp(Vector3(-side*.12,.05,1),power)
  var f=Vector3(-side*.15,.85+g*.4,.45).lerp(Vector3(-side*.1,.04,1),power)
  if kind[i]==1 and power>0:
   u=u.lerp(Vector3(side*.7,.05,.7),power)
   f=f.lerp(Vector3(-side*.85,.02,.5),power)
  if kind[i]==2 and power>0:
   f=f.lerp(Vector3(0,1,.65),power)
  aim_bone(i,upper,fore,u)
  aim_bone(i,fore,hand,f)
 sk.force_update_all_bone_transforms()
func fist_positions(i:int)->Dictionary:
 var result={}
 var sk=rigs[i] as Skeleton3D
 if sk==null: return result
 for side in ["left","right"]:
  var b=bone_id(sk,[side+"hand",side.substr(0,1)+"hand"])
  if b>=0: result[side]=sk.to_global(sk.get_bone_global_pose(b).origin)
 return result
func strike_contact(i:int)->bool:
 var fists=fist_positions(i)
 var target=fighters[1-i].position+Vector3.UP*1.65
 for side in fists:
  if kind[i]==0 and side!="left": continue
  if kind[i] in [1,2] and side!="right": continue
  var now:Vector3=fists[side]
  var before:Vector3=previous_fists[i].get(side,now)
  var nearest=Geometry3D.get_closest_point_to_segment(target,before,now)
  if nearest.distance_to(target)<.53: return true
 return false
func detail_arena():
 # Open mesh fence, industrial roof trusses, equipment and warm practical lights.
 for side in [-1,1]:
  for x in range(-20,21):
   part(self,Vector3(x*.25,.65,side*4),Vector3(.018,1.25,.018),Color("555d63"),0,.6)
  for z in range(-16,17):
   part(self,Vector3(side*5,.65,z*.25),Vector3(.018,1.25,.018),Color("555d63"),0,.6)
  for j in range(1,7):
   part(self,Vector3(0,j*.19,side*4),Vector3(10,.018,.018),Color("555d63"),0,.6)
   part(self,Vector3(side*5,j*.19,0),Vector3(.018,.018,8),Color("555d63"),0,.6)
  for x in range(-12,13,3):
   part(self,Vector3(x,3.1,side*10.45),Vector3(2.4,1.4,.06),Color("15191d"),0,.4)
   for k in range(3):
    part(self,Vector3(x,2.65+k*.45,side*10.39),Vector3(2.3,.035,.06),Color("64686b"),0,.5)
   part(self,Vector3(x,.65,side*9.5),Vector3(.85,1.3,.7),Color("494039"),0,.4)
  for x in [-4,4]:
   var lamp=part(self,Vector3(x,5.8,side*3.5),Vector3(.65,.22,.4),Color("d4b78b"),0,.4)
   var lm=lamp.material_override as StandardMaterial3D
   lm.emission_enabled=true
   lm.emission=Color("ffd7a0")
   lm.emission_energy_multiplier=1.4
 for x in range(-4,5):
  part(self,Vector3(x, .105,0),Vector3(.012,.008,7.8),Color("514940"))
 for z in range(-3,4):
  part(self,Vector3(0,.106,z),Vector3(9.8,.008,.012),Color("514940"))
 for x in [-4.85,4.85]:
  part(self,Vector3(x,.115,0),Vector3(.075,.008,7.8),Color("c49a48"))
 for z in [-3.85,3.85]:
  part(self,Vector3(0,.115,z),Vector3(9.8,.008,.075),Color("c49a48"))
func _ready():
 rng.randomize()
 var env=WorldEnvironment.new()
 env.environment=Environment.new()
 env.environment.background_mode=Environment.BG_COLOR
 env.environment.background_color=Color("10131b")
 env.environment.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
 env.environment.ambient_light_color=Color("aab6cc")
 env.environment.ambient_light_energy=.48
 add_child(env)
 part(self,Vector3(0,-.25,0),Vector3(28,.5,24),Color("292c30"))
 part(self,Vector3(0,.02,0),Vector3(10,.15,8),Color("62574c"),0,.15)
 for side in [-1,1]:
  for x in range(-5,6):
   part(self,Vector3(x,.65,side*4),Vector3(.045,1.3,.045),Color("7b8389"),0,.65)
  for z in range(-4,5):
   part(self,Vector3(side*5,.65,z),Vector3(.045,1.3,.045),Color("7b8389"),0,.65)
  for j in range(4):
   part(self,Vector3(0,.18+j*.34,side*(5.8+j)),Vector3(20,.35,1.0),Color("34373b"))
  for j in range(1,4):
   part(self,Vector3(0,j*.32,side*4),Vector3(10,.035,.035),Color("899197"),0,.6)
   part(self,Vector3(side*5,j*.32,0),Vector3(.035,.035,8),Color("899197"),0,.6)
  part(self,Vector3(0,4,side*11),Vector3(28,8,.35),Color("292b30"))
  part(self,Vector3(side*13,4,0),Vector3(.35,8,22),Color("292b30"))
  for x in [-10,-5,0,5,10]:
   part(self,Vector3(x,4,side*10.7),Vector3(.3,8,.4),Color("50545a"),0,.6)
   part(self,Vector3(x,7.6,0),Vector3(.22,.3,22),Color("45484d"),0,.6)
  var light=SpotLight3D.new()
  add_child(light)
  light.position=Vector3(side*4,6,2)
  light.look_at(Vector3.ZERO)
  light.light_color=Color("ffd3a0") if side==1 else Color("b7d5ff")
  light.light_energy=2.5
  light.spot_range=15
  light.spot_angle=48
  light.shadow_enabled=true
 detail_arena()
 fighters=[robot(0),robot(1)]
 camera=Camera3D.new()
 add_child(camera)
 camera.current=true
 camera.position=Vector3(0,3.7,8.5)
 camera.look_at(Vector3(0,1,0))
 music=AudioStreamPlayer.new()
 add_child(music)
 music.stream=load("res://music.ogg")
 music.volume_db=-12
 music.finished.connect(func(): music.play())
 music.play()
 fx=AudioStreamPlayer.new()
 add_child(fx)
 fx.stream=load("res://hit.wav")
 ui=CanvasLayer.new()
 add_child(ui)
 reset_positions()
 await loading_screen()
 menu()
func loading_screen():
 clear_ui()
 var bg=TextureRect.new()
 panel.add_child(bg)
 bg.texture=preload("res://loading.jpg")
 bg.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
 bg.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_COVERED
 bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
 bg.pivot_offset=Vector2(576,324)
 bg.scale=Vector2(1.07,1.07)
 var shade=ColorRect.new()
 panel.add_child(shade)
 shade.color=Color(0.015,0.025,0.045,.28)
 shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
 var bottom=ColorRect.new()
 panel.add_child(bottom)
 bottom.position=Vector2(0,440)
 bottom.size=Vector2(1152,208)
 bottom.color=Color(0.015,0.025,0.045,.85)
 var heading=label("NUREPIC RANGER",48,465,44)
 heading.modulate.a=0
 var sub=label("S T E E L   B O X I N G",51,523,22)
 sub.modulate=Color(.45,.8,1,0)
 var bar=ProgressBar.new()
 panel.add_child(bar)
 bar.position=Vector2(52,596)
 bar.size=Vector2(1048,8)
 bar.show_percentage=false
 var track=StyleBoxFlat.new()
 track.bg_color=Color(.13,.18,.24)
 var fill=StyleBoxFlat.new()
 fill.bg_color=Color(.25,.78,1)
 bar.add_theme_stylebox_override("background",track)
 bar.add_theme_stylebox_override("fill",fill)
 var info=label("ПОДГОТОВКА К БОЮ",52,563,16)
 var pct=label("0%",1030,563,16)
 var tween=create_tween().set_parallel(true)
 tween.tween_property(bg,"scale",Vector2.ONE,3.8).set_trans(Tween.TRANS_SINE)
 tween.tween_property(heading,"modulate:a",1.0,.85)
 tween.tween_property(sub,"modulate:a",1.0,1.1)
 tween.tween_method(func(v:float):
  bar.value=v
  pct.text="%d%%" % int(v)
  ,0.0,100.0,3.8).set_trans(Tween.TRANS_SINE)
 await tween.finished
 info.text="ГОТОВО"
 await get_tree().create_timer(.25).timeout
 var fade=create_tween()
 fade.tween_property(panel,"modulate:a",0.0,.4)
 await fade.finished
func reset_positions():
 velocity=[Vector3.ZERO,Vector3.ZERO]
 anim=[0.0,0.0]
 cooldown=[0.0,0.0]
 guard=false
 dodge=0.0
 enemy_guard=0.0
 guard_blend=[0.0,0.0]
 impact_done=[false,false]
 previous_fists=[{},{}]
 fighters[0].position=Vector3(-1.6,.1,0)
 fighters[1].position=Vector3(1.6,.1,0)
func clear_ui():
 if is_instance_valid(panel): panel.queue_free()
 panel=Control.new()
 ui.add_child(panel)
 panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
func button(t:String,x:float,y:float,w:float,h:float,cb:Callable)->Button:
 var b=Button.new()
 panel.add_child(b)
 b.position=Vector2(x,y)
 b.size=Vector2(w,h)
 b.text=t
 b.add_theme_font_size_override("font_size",22)
 b.pressed.connect(cb)
 return b
func label(t:String,x:float,y:float,sz:int)->Label:
 var l=Label.new()
 panel.add_child(l)
 l.position=Vector2(x,y)
 l.text=t
 l.add_theme_font_size_override("font_size",sz)
 return l
func menu_skin(color:Color, edge:Color)->StyleBoxFlat:
 var s=StyleBoxFlat.new()
 s.bg_color=color
 s.border_color=edge
 s.set_border_width_all(1)
 s.border_width_left=4
 s.set_corner_radius_all(2)
 s.shadow_color=Color(0,0,0,.45)
 s.shadow_size=5
 return s
func menu_rect(x:float,y:float,w:float,h:float,c:Color):
 var r=ColorRect.new()
 panel.add_child(r)
 r.position=Vector2(x,y)
 r.size=Vector2(w,h)
 r.color=c
 r.mouse_filter=Control.MOUSE_FILTER_IGNORE
 return r
func menu_background():
 clear_ui()
 var bg=TextureRect.new()
 panel.add_child(bg)
 bg.texture=preload("res://loading.jpg")
 bg.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
 bg.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_COVERED
 bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
 bg.mouse_filter=Control.MOUSE_FILTER_IGNORE
 var video=VideoStreamPlayer.new()
 panel.add_child(video)
 video.stream=preload("res://menu.ogv")
 video.expand=true
 video.loop=true
 video.volume_db=-80.0
 video.mouse_filter=Control.MOUSE_FILTER_IGNORE
 video.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
 video.play()
 menu_rect(0,0,1152,648,Color(.025,.022,.018,.18))
 var gradient=Gradient.new()
 gradient.colors=PackedColorArray([Color(.025,.028,.032,.99),Color(.025,.028,.032,.94),Color(.025,.028,.032,.12)])
 gradient.offsets=PackedFloat32Array([0,.35,.72])
 var tex=GradientTexture2D.new()
 tex.gradient=gradient
 tex.width=1152
 tex.height=2
 var side=TextureRect.new()
 panel.add_child(side)
 side.texture=tex
 side.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
 side.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
 side.mouse_filter=Control.MOUSE_FILTER_IGNORE
 menu_rect(0,0,1152,8,Color("b88a47"))
 menu_rect(0,600,1152,48,Color(.035,.038,.042,.96))
 menu_rect(0,600,1152,1,Color("7a7770"))
 for i in range(12):
  var stripe=menu_rect(12+i*19,615,8,22,Color("a77a38"))
  stripe.rotation=-.45
func menu_text(t:String,x:float,y:float,sz:int,c:Color)->Label:
 var l=label(t,x,y,sz)
 l.add_theme_color_override("font_color",c)
 l.add_theme_color_override("font_shadow_color",Color(0,0,0,.8))
 l.add_theme_constant_override("shadow_offset_x",2)
 l.add_theme_constant_override("shadow_offset_y",2)
 return l
func menu_btn(t:String,y:float,cb:Callable,primary:bool=false)->Button:
 var b=button(t,56,y,355,54,cb)
 b.alignment=HORIZONTAL_ALIGNMENT_LEFT
 b.add_theme_stylebox_override("normal",menu_skin(Color("9b682d") if primary else Color(.13,.14,.15,.94),Color("e7b76a") if primary else Color("747b80")))
 b.add_theme_stylebox_override("hover",menu_skin(Color("b8833d") if primary else Color("42474b"),Color("f2c47c")))
 b.add_theme_stylebox_override("pressed",menu_skin(Color("5d4228"),Color("e7b76a")))
 b.add_theme_stylebox_override("focus",menu_skin(Color(.3,.24,.16,.6),Color("f2c47c")))
 b.add_theme_color_override("font_color",Color("f3eee4"))
 b.add_theme_color_override("font_hover_color",Color.WHITE)
 b.modulate.a=0.0
 var tw=b.create_tween()
 tw.tween_interval(maxf(0,(y-235)/650))
 tw.tween_property(b,"modulate:a",1.0,.28)
 return b
func menu():
 active=false
 paused=false
 menu_background()
 menu_text("N U R  /  F I G H T  C L U B",56,32,17,Color("d6ac70"))
 menu_text("NUR EPIC",51,65,56,Color("e1e3e4"))
 menu_text("RANGER",51,119,74,Color("c3c9cc"))
 menu_text("S T E E L   B O X I N G",57,203,18,Color("d6ac70"))
 menu_rect(56,232,355,2,Color("a77a38"))
 menu_btn("  01   НАЧАТЬ БОЙ",250,start,true)
 menu_btn("  02   ГАРАЖ / ВЫБОР БОЙЦА",316,robot_menu)
 menu_btn("  03   НАСТРОЙКИ",382,menu_settings)
 menu_btn("  04   ВЫХОД",448,func(): get_tree().quit())
 menu_text("ВЫБРАННЫЙ БОЕЦ",57,524,14,Color("a9adb0"))
 menu_text(["ATOM","MIDAS"][selected],57,545,29,Color("f0c080"))
 menu_text("CRASH PALACE   /   OFFLINE",260,611,17,Color("c3c9cc"))
 menu_text("BUILD 0.27",1010,611,16,Color("d6ac70"))
func robot_menu():
 menu_background()
 menu_text("ГАРАЖ",56,65,54,Color("e1e3e4"))
 menu_text("ВЫБОР БОЙЦА",57,145,22,Color("d6ac70"))
 menu_text("Активный: "+["ATOM","MIDAS"][selected],57,185,21,Color("c3c9cc"))
 menu_btn("  ATOM"+("  ✓" if selected==0 else ""),250,func(): selected=0; robot_menu(),selected==0)
 menu_btn("  MIDAS"+("  ✓" if selected==1 else ""),316,func(): selected=1; robot_menu(),selected==1)
 menu_btn("  НАЗАД",448,menu)
func menu_settings():
 menu_background()
 menu_text("НАСТРОЙКИ",56,65,44,Color("e1e3e4"))
 menu_text("Громкость музыки",57,155,24,Color("d6ac70"))
 var slider=HSlider.new()
 panel.add_child(slider)
 slider.position=Vector2(57,205)
 slider.size=Vector2(350,28)
 slider.max_value=100
 slider.step=1
 slider.value=db_to_linear(music.volume_db)*100
 slider.value_changed.connect(func(v:float): music.volume_db=linear_to_db(maxf(v/100,.0001)))
 menu_btn("  МУЗЫКА: "+("ВЫКЛ" if music.stream_paused else "ВКЛ"),316,func(): music.stream_paused=not music.stream_paused; menu_settings())
 menu_btn("  НАЗАД",448,menu)
func start():
 hp=[100.0,100.0]
 wins=[0,0]
 round_no=1
 clock=120
 energy=100
 paused=false
 active=true
 reset_positions()
 hud()
func hud():
 clear_ui()
 status=label("",25,15,24)
 button("II",540,65,70,45,func(): paused=not paused)
 button("МЕНЮ",25,65,120,45,menu)
 button("КАМЕРА",620,65,150,45,func(): first_person=not first_person)
 for i in range(3):
  button(["ДЖЕБ","ХУК","АППЕРКОТ"][i],850+(i%2)*145,410+(i/2.0)*65,140,60,func(): attack(selected,i))
 button("СУПЕР",995,540,140,60,func(): attack(selected,3))
 button("БЛОК",850,540,140,60,func(): guard=not guard)
 button("УКЛОН",25,540,140,60,func(): dodge=.55)
func attack(i:int,k:int):
 if not active or paused or cooldown[i]>0: return
 if i==selected and k==3:
  if energy<35: return
  energy-=35
 kind[i]=k
 anim[i]=duration(i)
 impact_done[i]=false
 cooldown[i]=anim[i]+.25
func _physics_process(dt):
 if fighters.size()!=2: return
 for i in range(2):
  var other:int=1-i
  var v=fighters[other].position-fighters[i].position
  fighters[i].rotation.y=lerp_angle(fighters[i].rotation.y,atan2(v.x,v.z),minf(dt*12,1))
  fighters[i].rotation.x=lerpf(fighters[i].rotation.x,-reaction[i]*.12,minf(dt*9,1))
 if not active or paused: return
 enemy_guard=maxf(0,enemy_guard-dt)
 clock-=dt
 energy=minf(100,energy+dt*8)
 dodge=maxf(0,dodge-dt)
 var enemy:int=1-selected
 var dist=fighters[0].position.distance_to(fighters[1].position)
 var player=fighters[selected]
 var direction=Vector3(float(Input.is_physical_key_pressed(KEY_D))-float(Input.is_physical_key_pressed(KEY_A)),0,float(Input.is_physical_key_pressed(KEY_S))-float(Input.is_physical_key_pressed(KEY_W)))
 velocity[selected]=velocity[selected].move_toward(direction.normalized()*(.65 if guard or anim[selected]>0 else 1.8),dt*5.0)
 player.position+=velocity[selected]*dt
 player.position.x=clampf(player.position.x,-4.4,4.4)
 player.position.z=clampf(player.position.z,-3.4,3.4)
 var target_velocity:Vector3=(player.position-fighters[enemy].position).normalized()*1.35 if dist>1.25 and anim[enemy]<=0 and enemy_guard<=0 else Vector3.ZERO
 velocity[enemy]=velocity[enemy].move_toward(target_velocity,dt*7.0)
 fighters[enemy].position+=velocity[enemy]*dt
 var separation=fighters[1].position-fighters[0].position
 if separation.length()<1.05 and separation.length()>.001:
  var correction=separation.normalized()*(1.05-separation.length())*.5
  fighters[0].position-=correction
  fighters[1].position+=correction
 for i in range(2):
  fighters[i].position.x=clampf(fighters[i].position.x,-4.4,4.4)
  fighters[i].position.z=clampf(fighters[i].position.z,-3.4,3.4)
  reaction[i]=maxf(0,reaction[i]-dt*3)
  pose(i,dt)
 dist=fighters[0].position.distance_to(fighters[1].position)
 var forward=(fighters[enemy].position-player.position).normalized()
 if first_person:
  camera.position=player.position+Vector3.UP*2.15+forward*.35
  camera.look_at(camera.position+forward)
 else:
  camera.position=camera.position.lerp(player.position-forward*3.3+Vector3.UP*2.15,minf(dt*9,1))
  camera.look_at(player.position+forward*1.4+Vector3.UP*1.3)
 if cooldown[enemy]<=0 and dist<1.65 and enemy_guard<=0:
  if rng.randf()<.25:
   enemy_guard=.65
   cooldown[enemy]=.85
  else: attack(enemy,rng.randi_range(0,2))
 for i in range(2):
  cooldown[i]=maxf(0,cooldown[i]-dt)
  var old:float=anim[i]
  anim[i]=maxf(0,old-dt)
  var phase:float=1.0-anim[i]/duration(i)
  if old>0 and not impact_done[i] and phase>=.32 and phase<=.78 and strike_contact(i):
   impact_done[i]=true
   var damage:float=[6,10,13,24][kind[i]]
   if 1-i==selected and dodge>0: damage=0
   elif guard_blend[1-i]>.6: damage*=.22
   hp[1-i]=maxf(0,hp[1-i]-damage)
   if damage>0:
    reaction[1-i]=minf(1,damage/10)
    velocity[1-i]+=(fighters[1-i].position-fighters[i].position).normalized()*damage*.045
    fx.play()
  previous_fists[i]=fist_positions(i)
 status.text="ATOM %d%%     |     Раунд %d   %02d:%02d     |     MIDAS %d%%\nЭнергия %d%%   %s"%[hp[0],round_no,int(maxf(clock,0))/60,int(maxf(clock,0))%60,hp[1],energy,"БЛОК" if guard else ""]
 if clock<=0 or minf(hp[0],hp[1])<=0:
  var winner=0 if hp[0]>=hp[1] else 1
  wins[winner]+=1
  if wins[winner]>=2 or round_no>=3:
   active=false
   clear_ui()
   label("ПОБЕДА: "+["ATOM","MIDAS"][winner],350,200,40)
   button("В МЕНЮ",450,300,250,65,menu)
  else:
   round_no+=1
   clock=120
   hp=[100.0,100.0]
   energy=100
   reset_positions()
func _unhandled_key_input(event):
 if event is InputEventKey and event.pressed and not event.echo:
  match event.keycode:
   KEY_C: first_person=not first_person
   KEY_J: attack(selected,0)
   KEY_K: attack(selected,1)
   KEY_L: attack(selected,2)
   KEY_SPACE: attack(selected,3)
   KEY_B: guard=not guard
   KEY_SHIFT: dodge=.55
