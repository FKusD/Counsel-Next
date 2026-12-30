extends RefCounted
const PropModels=preload("res://mods/Counsel/prop_models.gd")

const Gear=preload("res://mods/Counsel/gear.gd")
# Minutes since midnight, sunlight, sky, ambient and colour.
const PERIODS=[
	["Рассвет",315,.48,.55,.63,"ffce9a",-.26],
	["День",780,1.,1.,1.,"ffffff",0.],
	["Закат",1185,.38,.37,.46,"ffa475",-.18],
	["Ночь",20,.082*1.28/1.76,.115,.19,"98b9ff",-.69]]
const PANELS={
	"street_new":[Vector3(0,0,17),PI/2,"у дороги напротив дома"],
	"firm_d_new_day":[Vector3(-14,5,5),PI/2,"центральный коридор"],
	"dvor17":[Vector3(-12,0,-8.76),0.,"щитовая у внутренней арки"]}
const CAPACITY=5.0
const FULL_TIME=10.0
var ambient=preload("res://mods/Counsel/yard/ambience.gd").new()
var weather=preload("res://mods/Counsel/weather.gd").new()
var field
var level
var period=-1
var online=true
var cabinet
var indicator
var panel_button
var where=""
var lamps={}
var baseline={}
var cooldown=0.
var cells={}
var spots={}
var veil
var held=false

# Night is a host roll on the courtyard only. The existing snapshot carries the period.
const ROUND_PERIODS=[0,1,2]
const COURT_PERIODS=[0,0,0,1,1,1,2,2,2,3]
static func pick_period(rng:RandomNumberGenerator,courtyard=false)->int:
	var pool=COURT_PERIODS if courtyard else ROUND_PERIODS
	return pool[rng.randi_range(0,pool.size()-1)]

var window_mesh
var window_glass
var shop_sign
var fixtures={}
var local_lights={}
var vaults=[]
var arch_lamps=[[],[]]
var window_level=0.
const LIT_WINDOWS=0
var bulbs=[]
var street_shadows=[]
var shadow_clock=0.
var wet=-1
func apply_rain():
	if not is_instance_valid(window_mesh) or not window_mesh.has_method("rain_finish"):return
	var state=3 if weather.storming else (2 if weather.kind==2 else (1 if weather.kind in [1,3,4,5] else 0))
	if wet!=state:
		wet=state
		window_mesh.rain_finish(wet)
		ambient.rain(wet>=2)

func focus_shadows(eye):
	# GL uses a full cubemap for each lamp. Keep near shadows at dusk and night.
	for light in street_shadows:
		if is_instance_valid(light):
			var reach=19. if light.shadow_enabled else 17.
			light.shadow_enabled=period!=1 and online and eye.distance_squared_to(light.global_position)<reach*reach

var work_lights=[]
# Small pools of light, parented to the actual destructible circuit.
func pool(source,point,reach,energy):
	var spot=SpotLight3D.new()
	spot.name="TaskLight"
	spot.spot_range=reach
	spot.spot_angle=67. if reach<1.5 else 53.
	spot.spot_angle_attenuation=1.24
	spot.light_color=Color("ffcf8f")
	spot.light_energy=energy
	spot.light_specular=.14 if reach<1.5 else .34
	source.add_child(spot)
	spot.global_position=point
	spot.global_rotation=Vector3(-PI/2,0,0)
	work_lights.append(spot)
	return spot

# The warm curtain backing is one surface. Panes themselves stay separate and breakable.
# Frosted glass sits inside the fixed metal cage. Parenting it to the
# switched light gives it the same visibility, lifetime and reset path.
func lit_glass(spot,centre,radii):
	var glass=MeshInstance3D.new()
	glass.name="Opal"
	var shell=SphereMesh.new()
	shell.radial_segments=24
	shell.rings=10
	var opal=StandardMaterial3D.new()
	opal.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	opal.albedo_color=Color("fff3db")
	opal.emission_enabled=true
	opal.emission=Color("ffe7bf")
	opal.emission_energy_multiplier=1.15
	shell.material=opal
	glass.mesh=shell
	glass.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	spot.add_child(glass)
	glass.global_transform=Transform3D(Basis.from_scale(radii*2.),centre)

func courtyard_light(index):
	var city=level.get_node_or_null("map/City")
	if city is MeshInstance3D and city.mesh.get_surface_count()>=2:
		window_mesh=city
		ambient.setup(level,city)
		PropModels.yard_details(level)
		window_glass=city.mesh.surface_get_material(LIT_WINDOWS).duplicate()
		window_level=[.18,0.,.37,.48][index]
		city.set_surface_override_material(LIT_WINDOWS,window_glass)
		shop_sign=city.mesh.surface_get_material(1).duplicate()
		city.set_surface_override_material(1,shop_sign)
	var compatibility=RenderingServer.get_current_rendering_method()=="gl_compatibility"
	for light in lamps:
		if not light is OmniLight3D:continue
		local_lights[light]=[light.layers,light.distance_fade_enabled,light.distance_fade_begin,light.distance_fade_length,light.distance_fade_shadow,light.shadow_enabled]
		# GL draws each shadowed local light in another pass. Preserve the
		# shadows from the suspended street lights and avoid per-pass fading.
		light.distance_fade_enabled=not compatibility
		if compatibility:light.shadow_enabled=light.get_parent().has_meta("canopy")
		light.distance_fade_begin=37. if light.get_parent().has_meta("canopy") else 24.
		light.distance_fade_length=7.
		light.distance_fade_shadow=21. if light.get_parent().has_meta("canopy") else 15.
		for bulb in light.get_parent().find_children("*","MeshInstance3D",true,false) if light.get_parent().name.begins_with("prop") else []:
			if not bulb.mesh:continue
			for i in bulb.mesh.get_surface_count():
				var material=bulb.get_active_material(i)
				if material is StandardMaterial3D and material.emission_enabled:
					var dim=material.duplicate()
					dim.emission_enabled=false
					dim.shading_mode=BaseMaterial3D.SHADING_MODE_PER_PIXEL
					dim.albedo_color=Color("90877a")
					bulbs.append([bulb,i,bulb.get_surface_override_material(i),dim])
		var point=light.global_position
		if light.name.begins_with("Lamp") and is_equal_approx(point.z,12.55) and is_equal_approx(point.y,.952):
			var flight=pool(light,point,4.52,4.11)
			flight.light_color=Color("ffe7c7")
			flight.spot_angle=65.
			flight.look_at(point+Vector3(0,-2.62,1.06))
			lit_glass(flight,Vector3(point.x,1.228,12.55),Vector3(.121,.101,.121))
		if point.x>15. and point.x<17. and point.z< -4. and point.z> -10. and light.name.begins_with("Lamp"):
			var bay=pool(light,point,4.35,3.98)
			bay.spot_angle=64.
			bay.look_at(Vector3(15.75,.662,-9.184 if point.z< -8 else -4.089))
		if point.x< -40 and light.name.begins_with("Lamp"):
			var restaurant=pool(light,point,4.35,4.65)
			restaurant.spot_angle=65.
			if point.z<8.7:restaurant.light_color=Color("ffeedb")
		if point.y<0 and light.name.begins_with("Lamp"):
			var room=point.z<14
			var work=pool(light,point,4.76 if room else 4.13,5.23 if room else 6.32)
			work.spot_angle=64.
			if point.z>=10:work.light_color=Color("ffead1")
			if is_equal_approx(point.z,15.9):
				lit_glass(work,Vector3(point.x,-.671,15.9),Vector3(.187,.048,.106))
			if point.is_equal_approx(Vector3(-.764,-1.34,12.536)):work.look_at(Vector3(-1.74,-2.04,12.52))
			elif room:work.look_at(point+Vector3(.34,-1.23,-.815))
		var mount=light.get_parent().global_position
		if mount.is_equal_approx(Vector3(-37.45,6.735,-1.73)):
			var dinner=pool(light,point,4.92,5.75)
			dinner.look_at(Vector3(-38.3,4.21,-2.81))
			dinner.light_color=Color("ffbf7c")
			var cold=pool(light,Vector3(-34.953,5.82,-.67),3.12,2.79)
			cold.look_at(Vector3(-34.97,4.17,-2.18))
			cold.light_color=Color("d4e7ef")
		if mount.is_equal_approx(Vector3(-36.51,6.735,5.08)):
			var lounge=pool(light,point,5.63,6.21)
			lounge.spot_angle=63.
			lounge.look_at(Vector3(-37.177,4.25,4.713))
			var shade=pool(light,Vector3(-34.76,5.921,3.09),4.6,2.87)
			shade.light_color=Color("b8d5ff")
			shade.look_at(Vector3(-36.261,3.98,4.91))
		if mount.is_equal_approx(Vector3(-37.4,6.735,10.06)):
			pool(light,point,4.62,3.89).look_at(Vector3(-36.48,4.87,11.86))
		if mount.is_equal_approx(Vector3(-23.6,3.19,13.45)):
			pool(light,point,4.62,4.46).look_at(Vector3(-21.121,.961,13.324))
		if mount.is_equal_approx(Vector3(-23.6,3.19,9.25)):
			var stair=pool(light,point,4.51,3.92)
			stair.light_color=Color("cbe4f3")
			stair.look_at(Vector3(-24.371,.144,10.367))
			stair.set_meta("starter",stair.light_energy)
		if mount.is_equal_approx(Vector3(4.72,6.75,8.72)):
			var steps=pool(light,Vector3(3.61,6.387,11.31),6.95,6.48)
			steps.look_at(Vector3(3.65,1.67,11.82))
		if mount.is_equal_approx(Vector3(4.48,10.31,9.29)):
			var landing=pool(light,Vector3(5.41,9.69,12.07),7.04,5.91)
			landing.look_at(Vector3(5.49,4.87,13.061))
		if mount.is_equal_approx(Vector3(19.74,10.31,14.42)):
			pool(light,Vector3(17.8,9.746,17.355),4.53,3.62)
		if mount.is_equal_approx(Vector3(10.24,10.31,14.61)):
			var keys=pool(light,Vector3(8.82,9.784,14.87),4.21,3.42)
			keys.look_at(Vector3(6.89,8.04,14.28))
		if mount.is_equal_approx(Vector3(-24.76,6.77,10.37)):
			var iron=pool(light,Vector3(-21.22,5.995,7.636),7.541,5.25)
			iron.look_at(Vector3(-21.94,2.38,5.59))
			var easel=pool(light,Vector3(-23.56,6.49,9.96),4.62,4.7)
			easel.light_color=Color("ffebc5")
			easel.look_at(Vector3(-21.86,4.92,11.72))
		if mount.is_equal_approx(Vector3(16,3.19,14)):pool(light,Vector3(15.91,2.238,12.94),2.16,1.54)
		if mount.is_equal_approx(Vector3(19.8,3.19,14)):pool(light,Vector3(21.14,2.238,12.94),2.16,1.54)
		if mount.is_equal_approx(Vector3(8.8,6.78,10.8)):
			pool(light,Vector3(8.545,4.582,9.17),1.14,.86)
			var wash=pool(light,Vector3(8.8,6.531,10.8),3.89,2.86)
			wash.light_color=Color("ffe5ba")
			wash.look_at(Vector3(6.7,5.24,10.698))
			var bounce=pool(light,Vector3(10.49,6.373,10.48),4.3,4.23)
			bounce.light_color=Color("ffe5bd")
			bounce.spot_angle=46.
			bounce.look_at(Vector3(12.877,4.086,9.94))
		if mount.is_equal_approx(Vector3(19.54,6.78,14.72)):
			var pendant=pool(light,Vector3(20.551,5.927,13.512),3.17,3.21)
			pendant.spot_angle=76.
			pendant.light_color=Color("ffcc8a")
			pendant.look_at(Vector3(21.14,4.251,13.506))
		if mount.is_equal_approx(Vector3(19.54,6.78,14.72)):pool(light,Vector3(21.589,4.581,15.122),1.14,.86)
		if mount.is_equal_approx(Vector3(-12,3.19,6)):
			var reading=pool(light,Vector3(-14.294,1.268,4.728),2.61,2.21)
			reading.spot_angle=78.
			reading.light_color=Color("ffce91")
			reading.look_at(Vector3(-14.872,.581,5.75))
		if mount.is_equal_approx(Vector3(-5.3,3.19,-20)):pool(light,Vector3(-7.06,1.389,-21.495),1.46,1.51)
		if mount.is_equal_approx(Vector3(-.2,3.19,-20)):pool(light,Vector3(-.43,1.354,-22.21),1.54,1.54)
		if mount.is_equal_approx(Vector3(-13,3.19,2.41)):pool(light,Vector3(-14.065,1.181,2.6),1.36,1.32)
		if light.get_parent().has_meta("canopy"):
			fixtures[light]=[light.omni_range,light.light_color,light.light_energy]
			light.omni_range=11.7
			light.light_color=Color("ffbd75")
			if compatibility:
				street_shadows.append(light)
				light.shadow_enabled=index!=1
			lamps[light]*=[.55,.09,.8,1.][index]*1.34
			continue
		var arch=point.y>3.7 and point.y<4.2
		if arch:arch_lamps[0 if point.z>0 else 1].append(light)
		var outdoors=point.y>2 and point.x> -34 and (point.z<8 or point.z>17)
		if light.get_parent().name.begins_with("prop") and light.omni_range<4.:
			fixtures[light]=[light.omni_range,light.light_color,light.light_energy]
			if arch:light.shadow_enabled=false
			var upstairs=point.y>5.9 and not outdoors
			light.omni_range=4.35 if arch else (4.1 if outdoors else (4.17 if upstairs else 3.83))
			if upstairs:lamps[light]*=1.19
			if point.y>9.6 or (point.y>6 and point.x< -20 and not outdoors):
				light.omni_range=5.28
				lamps[light]*=1.98
			if mount.is_equal_approx(Vector3(4.72,6.75,15.11)):
				light.omni_range=6.97
				lamps[light]*=2.1
			if mount.z<=-19 and mount.x>-8 and mount.x<2:
				light.omni_range=4.97
				lamps[light]*=1.91
			light.light_color=Color("ffcc88" if outdoors or arch else "ffdda6")
			lamps[light]*=.57 if arch else (1.09 if outdoors else 1.03)
			if mount.is_equal_approx(Vector3(-12,3.19,6)) or mount.is_equal_approx(Vector3(-13,3.19,2.41)):
				light.omni_range=5.17
				light.light_color=Color("ffdda7")
				lamps[light]*=1.81
			if mount.x< -17.5 and mount.x> -22.5 and mount.z< -11.6 and mount.z> -16.3:
				light.light_color=Color("ffcc92" if mount.x< -20 else "d3e2e8")
				light.omni_range=3.92
				lamps[light]*=1.58 if mount.x< -20 else .96
	if is_instance_valid(city) and compatibility:
		for part in city.get_children():
			if not part.mesh.has_meta("vault"):continue
			var group=arch_lamps[part.mesh.get_meta("vault")-11]
			if group.size()!=3:continue
			var wash=ShaderMaterial.new()
			wash.shader=Shader.new()
			wash.shader.code=VAULT_LIGHT
			wash.set_shader_parameter("plaster",part.mesh.surface_get_material(0).albedo_texture)
			for i in 3:
				wash.set_shader_parameter("bulb"+str(i),group[i].global_position)
				group[i].visibility_changed.connect(sync_vaults)
			vaults.append([part,wash,group])
			part.set_surface_override_material(0,wash)

# A local diffuse contribution for the curved soffits on the GL path. The
# Compatibility renderer can drop the arch lamps from the per-mesh light list.
# Visibility comes from the actual destructible lights, including resets.
const VAULT_LIGHT="""
shader_type spatial;
render_mode cull_disabled;
uniform sampler2D plaster : source_color, repeat_enable, filter_linear_mipmap;
uniform vec3 bulb0;
uniform vec3 bulb1;
uniform vec3 bulb2;
uniform vec3 power;
varying vec3 world;
void vertex(){ world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
float falloff(vec3 pos){
	vec3 delta=pos-world;
	return 1.0/(0.85+dot(delta,delta));
}
void fragment(){
	vec3 wall=texture(plaster,UV).rgb;
	float relief=COLOR.r;
	ALBEDO=wall*relief;
	ROUGHNESS=0.93;
	vec3 weights=vec3(falloff(bulb0),falloff(bulb1),falloff(bulb2));
	EMISSION=wall*vec3(1.0,0.71,0.37)*dot(weights,power)*.63*relief;
}
"""

func sync_vaults():
	for vault in vaults:
		var strength=Vector3.ZERO
		for i in 3:
			var bulb=vault[2][i]
			if online and is_instance_valid(bulb) and bulb.is_visible_in_tree():
				strength[i]=lamps.get(bulb,0.)*[1.91,3.54,1.66,1.][period]
		vault[1].set_shader_parameter("power",strength)

func court_environment(env,index):
	# Daylight uses the game's own street colour grade, loaded from its PCK.
	# Preserve our local sky after dark so the grid can still black out the court.
	if index!=3:
		var street=load("res://levels/maps/street/env_street.tres")
		env.tonemap_mode=street.tonemap_mode
		env.tonemap_exposure=street.tonemap_exposure
		env.adjustment_enabled=street.adjustment_enabled
		var lut=street.adjustment_color_correction
		if lut is GradientTexture2D and lut.gradient:
			# Mix with the identity ramp without mutating the shared game asset.
			var grade=lut.duplicate()
			grade.gradient=lut.gradient.duplicate()
			for i in grade.gradient.get_point_count():
				var v=grade.gradient.get_offset(i)
				grade.gradient.set_color(i,Color(v,v,v).lerp(grade.gradient.get_color(i),[.48,.395,.32][index]))
			env.adjustment_color_correction=grade
		env.adjustment_contrast=street.adjustment_contrast*(.988 if index==1 else (1.025 if index==2 else 1.))
		env.adjustment_brightness=street.adjustment_brightness
		env.adjustment_saturation=street.adjustment_saturation*(.874 if index==1 else 1.)
		env.glow_enabled=street.glow_enabled
		env.glow_intensity=street.glow_intensity
		env.glow_bloom=street.glow_bloom
	env.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_sky_contribution=0.
	env.ambient_light_color=Color(["dfbdbe","c0c6ce","c6a9b5","7389bc"][index])
	if RenderingServer.get_current_rendering_method()=="forward_plus":
		env.ssao_enabled=true
		env.ssao_radius=.48
		env.ssao_intensity=.97
		env.ssao_power=1.18
	env.ambient_light_energy=[.212,.467,.171,.064][index]
	env.background_energy_multiplier=[.51,.76,.23,.095][index]
	env.fog_light_color=Color(["b7adb0","b0c1c6","af8375","304567"][index])
	env.fog_light_energy=[.54,.8,.25,.04][index]
	env.fog_sky_affect=.26
	env.fog_density=[.005,.0046,.005,.0024][index]
	env.reflected_light_source=Environment.REFLECTION_SOURCE_DISABLED if index==3 else Environment.REFLECTION_SOURCE_SKY
	env.sky=env.sky.duplicate()
	var sky=env.sky.sky_material.duplicate()
	sky.sky_top_color=Color(["566d97","477ca2","38395d","192541"][index])
	sky.sky_horizon_color=Color(["ffb684","d8dbcf","ff8856","314369"][index])
	sky.ground_horizon_color=sky.sky_horizon_color
	env.sky.sky_material=sky


static func location(l)->String:
	if not is_instance_valid(l):return ""
	var path=l.scene_file_path
	if "level_reference" in l and l.level_reference!=null:path=l.level_reference.level_path
	return path.get_file().get_basename()

func setup(index,sky=0):
	level=field.mod.gm.level
	if not is_instance_valid(level) or not level.has_node("map"):return
	var key=location(level)
	period=index
	for light in level.get_node("map").find_children("*","Light3D",true,false):
		if light is DirectionalLight3D:
			baseline[light]=[light.light_energy,light.light_color,light.rotation]
		else:lamps[light]=light.light_energy
	if key=="dvor17":courtyard_light(index)
	var p=PERIODS[index]
	for sun in baseline:
		if index==1:continue
		sun.light_energy*=p[2]
		sun.light_color=Color("829ed9") if key=="dvor17" and index==3 else Color(p[5])
		sun.rotation.x=p[6]
		if index==2:sun.rotation.y+=PI
	if "world_environment" in level and is_instance_valid(level.world_environment):
		var env=level.saved_environment
		if env:
			baseline["env"]=env
			var fresh=env.duplicate()
			fresh.background_energy_multiplier*=p[3]
			fresh.ambient_light_energy*=p[4]
			fresh.fog_light_energy*=p[3]
			if key=="dvor17" and fresh.sky:court_environment(fresh,index)
			if level.world_environment.environment==env:level.world_environment.environment=fresh
			level.saved_environment=fresh
	if "time" in level:
		baseline["time"]=level.time
		level.time=p[1]*60
	weather.apply(level,baseline,level.saved_environment if baseline.has("env") else null,sky,key=="dvor17")
	apply_rain()
	if key=="dvor17" and index==3 and baseline.has("env"):
		level.saved_environment.fog_light_color=Color("304567")
	if not PANELS.has(key):return
	var slot=PANELS[key]
	where=slot[2]
	cabinet=Node3D.new()
	cabinet.name="CounselPower"
	level.add_child(cabinet)
	var panel=level.get_node_or_null("map/Panel") if key=="dvor17" else null
	cabinet.position=panel.position if panel else slot[0]
	cabinet.rotation.y=slot[1]
	PropModels.panel(cabinet)
	indicator=Gear.solid(cabinet,Vector3(.11,.094,.15),Vector3(0,1.32,.26),"60cf68")
	var label=Label3D.new()
	cabinet.add_child(label)
	label.position=Vector3(0,1.562,.2)
	label.text="⚡  380 В"
	label.font_size=34
	label.pixel_size=.003
	label.modulate=Color("ffe6a1")
	panel_button=Gear.interaction(cabinet,indicator,Vector3(0,1.27,.24),Vector3(.66,.82,.28),"Главный щиток","",interact)
	set_power(true)

func interact(h,_alternate):
	if is_instance_valid(h) and h.id==field.mod.uid:field.request("breaker")

func snapshot():
	return {"storm":weather.storming,"weather":weather.kind,"period":period,"online":online,"cells":cells.duplicate(true)}

func receive(d):
	if period<0 and d.period>=0:setup(d.period,d.get("weather",0))
	weather.storm(d.get("storm",false))
	apply_rain()
	if online!=d.online:set_power(d.online)
	cells=d.cells.duplicate(true)

func set_power(on):
	online=on
	ambient.set_power(on)
	shadow_clock=0.
	for spot in work_lights:
		if is_instance_valid(spot):spot.visible=on
	sync_vaults()
	if is_instance_valid(window_glass):
		if period==3 and baseline.has("env") and is_instance_valid(level):
			level.saved_environment.ambient_light_energy=.103 if on else .064
		window_glass.emission_energy_multiplier=window_level if on else 0.
		shop_sign.emission_energy_multiplier=[.61,.14,.82,.96][period] if on else 0.
	for bulb in bulbs:
		if is_instance_valid(bulb[0]):bulb[0].set_surface_override_material(bulb[1],bulb[2] if on else bulb[3])
	if is_instance_valid(panel_button):
		panel_button.description="Отключить питание" if on else "Вернуть питание"
		panel_button.update()
	for l in lamps:
		if is_instance_valid(l):
			l.light_energy=lamps[l] if on else 0.
			if l in local_lights:l.layers=local_lights[l][0] if on else 0
	if is_instance_valid(indicator):
		indicator.position.y=1.32 if on else 1.14
		var m=indicator.material_override
		m.emission_enabled=true
		m.albedo_color=Color("59e390" if on else "ff5332")
		m.emission=m.albedo_color

func near(h):
	if not is_instance_valid(cabinet) or not field.able(h):return false
	var point=indicator.global_position
	var eye=h.eyespoint.global_position
	return eye.distance_to(point)<=2.12 and visible_line(eye,point,h,null)

func flip(h):
	if cooldown>0 or not near(h):return false
	set_power(not online)
	cooldown=3.
	return true

func grant(id):
	cells[id]={"remaining":CAPACITY,"on":false,"locked":false}

func toggle(id,on):
	if not cells.has(id):return false
	var c=cells[id]
	if on and (c.locked or c.remaining<=0):return false
	c.on=on
	return true

static func advance(c,dt):
	var previous=c.locked
	if c.on:
		c.remaining=maxf(0.,c.remaining-dt)
		if c.remaining<.00001:
			c.remaining=0.
			c.locked=true
			c.on=false
	else:
		c.remaining=minf(CAPACITY,c.remaining+dt*CAPACITY/FULL_TIME)
		if c.remaining>=CAPACITY-.00001:
			c.remaining=CAPACITY
			c.locked=false
	return previous!=c.locked

func visible_line(a,b,source,target):
	var excluded=field.ride.ignored(source,false)
	if is_instance_valid(target):excluded.append_array(field.ride.ignored(target,false))
	var q=PhysicsRayQueryParameters3D.create(a,b,1|16|64,excluded)
	q.hit_from_inside=true
	return field.get_viewport().world_3d.direct_space_state.intersect_ray(q).is_empty()

func glare(source,target)->float:
	if source==target or not field.able(target):return 0.
	var a=source.eyespoint
	var b=target.eyespoint
	var dir=a.global_position.direction_to(b.global_position)
	var dist=a.global_position.distance_to(b.global_position)
	if dist>=15. or dist<.05:return 0.
	var focus=smoothstep(.94,.986,dir.dot(a.global_basis.z.normalized()))
	var facing=smoothstep(.32,.88,-dir.dot(b.global_basis.z.normalized()))
	if focus*facing==0 or not visible_line(a.global_position,b.global_position,source,target):return 0.
	return focus*facing*(1.-smoothstep(4.,15.,dist))*.93

func tick(dt):
	weather.tick(field,dt)
	apply_rain()
	shadow_clock-=dt
	if shadow_clock<=0 and not street_shadows.is_empty():
		shadow_clock=.29
		var camera=field.get_viewport().get_camera_3d()
		if is_instance_valid(camera):focus_shadows(camera.global_position)
	cooldown=maxf(0.,cooldown-dt)
	var mod=field.mod
	var local=field.human(mod.uid)
	ambient.tick(local,dt)
	var elapsed=Time.get_ticks_msec()*.001
	for spot in work_lights:
		if is_instance_valid(spot) and spot.has_meta("starter"):
			var blink=fmod(elapsed,14.61)
			spot.light_energy=spot.get_meta("starter")*(.29 if blink<.085 or (blink>.17 and blink<.224) else .99+.01*sin(elapsed*16.))
	var intensity=0.
	if is_instance_valid(panel_button):panel_button.enabled=mod.gm.current_phase==3 and field.ride.local_kind()==""
	if held and (field.open or mod.opened or not field.able(local) or not Input.is_physical_key_pressed(KEY_L) or not field.get_window().has_focus()):
		held=false
		field.request("lamp_off")
	for id in cells:
		var h=field.human(id)
		var cell=cells[id]
		if cell.on and mod.is_host() and (not field.able(h) or field.ride.running.has(id) or mod.gm.current_phase!=3 or id not in mod.participants()):
			cell.on=false
			field.changed=true
		if advance(cell,dt) and mod.is_host():field.changed=true
		if not cell.on or not field.able(h):
			if spots.has(id):
				if is_instance_valid(spots[id]):spots[id].queue_free()
				spots.erase(id)
			continue
		if not is_instance_valid(spots.get(id)):
			var light=SpotLight3D.new()
			light.spot_range=19.
			light.spot_angle=20.
			light.light_energy=8.
			light.light_color=Color("f2f5ff")
			light.shadow_enabled=true
			level.add_child(light)
			if id!=mod.uid:PropModels.flashlight(light)
			spots[id]=light
		var eye=h.eyespoint.global_transform.orthonormalized()
		spots[id].global_transform=Transform3D(eye.basis*Basis(Vector3.UP,PI),eye*Vector3(.08,-.06,.11))
		if field.ride.local_kind()=="":intensity=maxf(intensity,glare(h,local))
	if intensity>0 and not is_instance_valid(veil):
		veil=ColorRect.new()
		veil.mouse_filter=Control.MOUSE_FILTER_IGNORE
		veil.color=Color(1,.99,.92,0)
		field.hud.add_child(veil)
		veil.set_anchors_preset(Control.PRESET_FULL_RECT)
	if is_instance_valid(veil):
		veil.color.a=move_toward(veil.color.a,intensity,dt*(4.5 if intensity>veil.color.a else 2.3))
		veil.visible=veil.color.a>.001

func info():
	if period<0:return ""
	var title=PERIODS[period][0]+" · "+("Ливень" if weather.storming else weather.NAMES[weather.kind])
	if where=="":return title
	return "%s   ·   Свет %s   ·   Щиток — %s" % [title,"включён" if online else "отключён",where]

func reset():
	ambient.reset()
	if wet>=0 and is_instance_valid(window_mesh):window_mesh.rain_finish(-1)
	wet=-1
	street_shadows.clear()
	weather.reset()
	set_power(true)
	for spot in work_lights:
		if is_instance_valid(spot):spot.free()
	work_lights.clear()
	if is_instance_valid(window_mesh):
		window_mesh.set_surface_override_material(LIT_WINDOWS,null)
		window_mesh.set_surface_override_material(1,null)
	shop_sign=null
	for vault in vaults:
		if is_instance_valid(vault[0]):vault[0].set_surface_override_material(0,null)
		for bulb in vault[2]:
			if is_instance_valid(bulb) and bulb.visibility_changed.is_connected(sync_vaults):bulb.visibility_changed.disconnect(sync_vaults)
	vaults.clear()
	arch_lamps=[[],[]]
	window_mesh=null
	window_glass=null
	for light in fixtures:
		if is_instance_valid(light):
			light.omni_range=fixtures[light][0]
			light.light_color=fixtures[light][1]
			light.light_energy=fixtures[light][2]
	for light in local_lights:
		if not is_instance_valid(light):continue
		var state=local_lights[light]
		light.distance_fade_enabled=state[1]
		light.distance_fade_begin=state[2]
		light.distance_fade_length=state[3]
		light.distance_fade_shadow=state[4]
		light.shadow_enabled=state[5]
	local_lights.clear()
	fixtures.clear()
	bulbs.clear()
	if is_instance_valid(level):
		if baseline.has("time"):level.time=baseline.time
		if baseline.has("env"):
			if is_instance_valid(level.world_environment) and level.world_environment.environment==level.saved_environment:level.world_environment.environment=baseline.env
			level.saved_environment=baseline.env
		for l in baseline:
			if typeof(l)!=TYPE_OBJECT or not is_instance_valid(l):continue
			l.light_energy=baseline[l][0]
			l.light_color=baseline[l][1]
			l.rotation=baseline[l][2]
	for n in spots.values()+[cabinet,veil]:
		if is_instance_valid(n):n.queue_free()
	cabinet=null
	panel_button=null
	indicator=null
	veil=null
	period=-1
	where=""
	cooldown=0
	level=null
	held=false
	cells.clear()
	spots.clear()
	lamps.clear()
	baseline.clear()
