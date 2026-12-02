"""The procedural low-poly props: one function per prop, each returning a Model (model.py).

python3 generate_assets.py            rewrites every assets/<NN_name>.glb and asset_manifest.json

Needs the pinned versions in requirements.txt (trimesh 4.5.3). The GLBs feed
pipeline/scene/build_pixel_scene.py, which places them in the room. Conventions (sizes, naming,
glowing parts, colours) are in ASSET_GUIDE.md; how to add a prop is in docs/HOW_TO.md.
"""
import json, math
import numpy as np
import trimesh
from model import Model, PAL, ROOT, OUT

def workbench():
 m=Model('Wooden workbench')
 # 2.05 wide, .77 deep; 0.92 tall
 for x in [-.89,.89]:
  for y in [-.28,.28]:
   m.box('squared_oak_leg',(x,y,.42),(.115,.115,.84),'walnut')
   m.box('steel_foot_plate',(x,y,.035),(.14,.14,.07),'steel_dark')
 m.box('rear_stretcher',(0,.29,.30),(1.83,.07,.10),'walnut')
 m.box('front_stretcher',(0,-.29,.30),(1.83,.07,.1),'walnut')
 m.box('end_stretcher_left',(-.89,0,.29),(.07,.62,.09),'walnut')
 m.box('end_stretcher_right',(.89,0,.29),(.07,.62,.09),'walnut')
 m.box('lower_shelf',(0,.0,.34),(1.75,.57,.045),'wood_dark')
 for i in range(5):
  m.box('tabletop_plank',(0,-.34+i*.17,.90),(2.06,.166,.11),'wood_light' if i%2 else 'oak')
 m.box('tabletop_front_nosing',(0,-.425,.9),(2.11,.06,.13),'walnut_light')
 m.box('top_side_nosing_left',(-1.025,0,.9),(.065,.83,.13),'wood_dark')
 m.box('top_side_nosing_right',(1.025,0,.9),(.065,.83,.13),'wood_dark')
 for x in [-.87,.87]:
  for y in [-.295,.25]:
   m.cyl('recessed_table_bolt',(x,y,.964),.015,.004,'steel_dark',sections=8)
 # hanging drawer under tabletop
 m.box('drawer_body',(0,-.365,.735),(.72,.16,.24),'wood_dark')
 m.box('drawer_face',(0,-.461,.735),(.70,.03,.21),'wood_light')
 m.box('drawer_pull',(0,-.487,.735),(.20,.026,.022),'steel')
 for x in [-.095,.095]: m.cyl('drawer_knob_pin',(x,-.50,.735),.017,.025,'steel_light','y',10)
 # clamp vise mounted left
 # bench vice, scaled down by VK about where it bolts onto the top (it was big enough to hide the radio)
 VK,VA=.6,np.array([-.75,-.23,.945])
 vp=lambda p:tuple(VA+(np.array(p)-VA)*VK)
 vs=lambda sz:tuple(v*VK for v in sz)
 m.box('vice_base',vp((-.75,-.23,1.01)),vs((.26,.20,.13)),'steel')
 m.box('vice_jaw_fixed',vp((-.75,-.16,1.11)),vs((.27,.045,.21)),'steel_dark')
 m.box('vice_jaw_mobile',vp((-.75,-.37,1.11)),vs((.27,.045,.21)),'steel')
 m.rod('vice_screw',vp((-.75,-.41,1.0)),vp((-.75,-.62,1.0)),.022*VK,'silver')
 m.rod('vice_handle',vp((-.86,-.62,1.0)),vp((-.64,-.62,1.0)),.018*VK,'steel_light')
 return m

def radio():
 # industrial HF base station (ham radio): a steel transceiver with rack handles, big tuning
 # knob, frequency readout and signal meter, stacked on a bench power supply with two analog
 # meters; hand mic on the side, coax up the wall to the roof antenna.
 # The story needs one 'speaker_panel' with 'speaker_grill_bar's (pulled out until the PA
 # speaker fixes it) and 'lcd_*' parts (they light up once it works).
 m=Model('HF base station (ham radio)')
 F=.015                                       # foot height
 PW,PD,PH=.44,.28,.10                         # power supply
 W,D,H=.50,.32,.17                            # transceiver, sitting on the supply
 back=D/2                                     # both units' backs line up
 # ---- power supply
 py=back-PD/2
 for x in [-.17,.17]:
  for y in [py-.10,py+.10]:m.box('rubber_foot',(x,y,F/2),(.05,.05,F),'black')
 pz=F+PH/2
 m.box('power_supply_case',(0,py,pz),(PW,PD,PH),'steel_dark')
 pf=py-PD/2-.005
 m.box('psu_front_panel',(0,pf,pz),(PW-.02,.01,PH-.016),'steel')
 for x in [-.13,-.03]:
  m.box('psu_meter_bezel',(x,pf-.008,pz+.005),(.085,.01,.065),'black')
  m.box('psu_meter_face',(x,pf-.014,pz+.005),(.07,.006,.048),'off_white')
  m.rod('psu_meter_needle',(x-.012,pf-.019,pz-.012),(x+.012,pf-.019,pz+.02),.003,'red')
 m.box('psu_power_switch',(.08,pf-.01,pz+.01),(.035,.016,.03),'red')
 m.cyl('psu_binding_post',(.14,pf-.012,pz-.015),.012,.02,'red','y',10)
 m.cyl('psu_binding_post',(.18,pf-.012,pz-.015),.012,.02,'black','y',10)
 # ---- transceiver
 z0=F+PH
 zc=z0+H/2
 m.box('transceiver_case',(0,0,zc),(W,D,H),'steel')
 for i in range(6):m.box('case_top_vent',(0,-.08+i*.035,z0+H+.002),(.30,.014,.004),'charcoal')
 for i in range(8):m.box('heatsink_fin',(-.175+i*.05,back+.012,zc),(.008,.024,H*.8),'steel_dark')
 yf=-D/2-.006                                  # front panel, and the parts mounted on it
 m.box('front_panel',(0,yf,zc),(W-.02,.012,H-.02),'steel_light')
 y1=yf-.009
 # speaker grill on the left
 m.box('speaker_panel',(-.165,y1,zc),(.13,.008,.13),'charcoal')
 for i in range(5):m.box('speaker_grill_bar',(-.165,y1-.006,zc-.05+i*.025),(.11,.008,.011),'steel_dark')
 # frequency readout and signal meter along the top
 m.box('readout_bezel',(.03,y1,zc+.04),(.19,.01,.055),'black')
 m.box('lcd_glass',(.03,y1-.006,zc+.04),(.16,.006,.032),'screen')
 for k in range(6):m.box('lcd_digit',(-.03+k*.024,y1-.01,zc+.04),(.014,.004,.02),'screen_dark')
 m.box('meter_bezel',(.185,y1,zc+.04),(.09,.01,.06),'black')
 m.box('meter_face',(.185,y1-.006,zc+.04),(.07,.006,.042),'off_white')
 m.rod('meter_needle',(.17,y1-.011,zc+.024),(.195,y1-.011,zc+.054),.003,'red')
 # big tuning knob, small knobs, switches
 m.cyl('vfo_knob_skirt',(.03,y1-.004,zc-.035),.048,.012,'silver','y',20)
 m.cyl('vfo_knob',(.03,y1-.025,zc-.035),.04,.035,'charcoal','y',20)
 m.cyl('vfo_finger_dimple',(.052,y1-.044,zc-.022),.008,.006,'steel','y',10)
 for x in [.15,.205]:
  m.cyl('control_knob_outer',(x,y1-.012,zc-.02),.019,.022,'charcoal','y',12)
  m.cyl('control_knob_center',(x,y1-.025,zc-.02),.008,.006,'brass','y',8)
 for k in range(3):m.rod('toggle_switch',(.135+k*.035,y1,zc-.062),(.135+k*.035,y1-.025,zc-.055),.005,'silver')
 m.box('power_switch',(-.065,y1-.006,zc+.04),(.03,.014,.028),'red')
 m.box('band_selector',(-.065,y1-.008,zc-.025),(.03,.016,.042),'orange')
 # rack handles on the front corners
 hy=yf-.045
 for x in [-W/2+.012,W/2-.012]:
  m.rod('front_handle',(x,yf,zc-.06),(x,hy,zc-.06),.009,'silver')
  m.rod('front_handle',(x,hy,zc-.06),(x,hy,zc+.06),.009,'silver')
  m.rod('front_handle',(x,hy,zc+.06),(x,yf,zc+.06),.009,'silver')
 # hand mic on a clip on the right side, its coiled cord down to the bench and into a side jack
 xs=W/2
 m.box('mic_hanger_clip',(xs+.006,-.06,zc+.045),(.012,.025,.03),'steel_dark')
 m.box('hand_mic',(xs+.025,-.06,zc-.005),(.035,.05,.085),'black')
 m.box('mic_ptt_button',(xs+.044,-.06,zc+.005),(.006,.018,.03),'steel_light')
 m.cyl('mic_jack',(xs+.004,-.12,zc-.05),.01,.012,'brass','x',8)
 cord=[(xs+.025,-.06,zc-.05),(xs+.035,-.08,F+.04),(xs+.02,-.10,F+.02),(xs+.035,-.115,F+.05),(xs+.006,-.12,zc-.05)]
 for a,b in zip(cord,cord[1:]):m.rod('mic_cord',a,b,.006,'black')
 # coax from the rear connector up the wall into the ceiling beam (roof antenna), clipped on the way
 cx,cy=-.23,back+.034
 m.cyl('coax_connector',(cx,back+.012,zc+.03),.012,.024,'brass','y',10)
 m.rod('coax_cable',(cx,back+.024,zc+.03),(cx,cy,zc+.07),.007,'black')
 m.rod('coax_cable',(cx,cy,zc+.07),(cx,cy,2.0),.007,'black')
 for z in [.8,1.4]:m.box('coax_clip',(cx,cy+.004,z),(.03,.012,.02),'steel_light')
 # status light between the power switch and the band selector: dark while the radio is dead,
 # red once it has power, blinking for a call (scripts/room/ambience.gd). Added last so the parts
 # above keep their numbered material names (ambience.gd's RADIO_LCD_MATS).
 m.box('radio_lamp_bezel',(-.065,y1-.004,zc+.011),(.03,.008,.02),'black')
 m.box('radio_led',(-.065,y1-.009,zc+.011),(.02,.006,.012),'screen_dark')
 return m

def microfiche_reader():
 # wall-mounted microfiche display, hung where the paper map was: a map-sized rear-projection
 # screen in a wooden map frame on a shallow steel housing, with a control strip below (fiche card
 # pocket, focus and scan knobs). Heights are absolute (screen centre at Z0) and the back sits on
 # the wall, so the scene places it with y_back and no surface. The game draws a turning globe on
 # 'fiche_screen' while it is idle; nothing else may use an emissive keyword (screen, lcd, display,
 # lens, flame).
 m=Model('Wall-mounted microfiche display')
 Z0=2.02
 W,H=.78,.54                                  # screen
 m.box('viewer_housing',(0,.16,Z0),(W+.04,.08,H+.04),'steel_dark')
 m.frame('map_frame',W+.10,H+.10,(0,.11,Z0),.05,.035,'walnut')
 m.box('fiche_screen',(0,.118,Z0),(W,.008,H),'screen')
 m.box('frame_label_plate',(0,.091,Z0-H/2-.025),(.14,.006,.022),'brass')
 for x in [-.30,.30]:m.box('hanging_bracket',(x,.18,Z0+H/2+.07),(.04,.04,.06),'steel')
 zc=Z0-H/2-.05-.07                            # control strip, just under the frame
 m.box('control_strip',(0,.16,zc),(.50,.08,.12),'steel')
 m.box('fiche_card',(.13,.118,zc),(.13,.004,.085),'navy')
 m.box('fiche_card_header',(.13,.115,zc+.03),(.13,.005,.014),'off_white')
 for x in [-.18,-.10]:m.cyl('focus_knob',(x,.11,zc),.022,.02,'black','y',12)
 m.box('power_switch',(-.02,.116,zc+.02),(.03,.015,.02),'red')
 m.box('status_light',(-.02,.116,zc-.025),(.012,.012,.012),'aqua')
 return m

def cabinet(open_state=False):
 m=Model('Supply cabinet '+('open' if open_state else 'closed'))
 m.box('cabinet_shell',(0,.0,1.02),(1.17,.54,1.83),'cream_shadow')
 m.box('inset_dark_interior',(0,-.281,1.03),(1.03,.008,1.64),'wood_darkest')
 # internal shelves
 for z in [.45,.91,1.39]:
  m.box('interior_shelf',(0,-.08,z),(1.04,.42,.048),'wood_light')
 m.box('thick_top_cap',(0,0,1.97),(1.30,.65,.12),'walnut_light')
 m.box('bottom_plinth',(0,0,.102),(1.22,.60,.14),'wood_dark')
 for x in [-.515,.515]:m.box('cabinet_side_trim',(x,-.29,1.015),(.058,.053,1.71),'walnut')
 # products appear when open
 if open_state:
  for x,z,r,h,c in [(-.33,.57,.075,.15,'steel'),(-.1,.56,.065,.17,'red'),(.20,.56,.07,.16,'steel'),(-.27,1.02,.09,.15,'aqua'),(.16,1.06,.105,.22,'olive'),(-.24,1.57,.07,.22,'steel'),(.21,1.55,.09,.23,'canvas')]:
   m.cyl('supply_tin_or_canister',(x,-.16,z),r,h,c,sections=10)
 # doors closed flush or opened to the side (yaw around outboard hinge)
 for side in (-1,1):
  cx=side*.275
  if not open_state:
   m.box('removable_door_panel',(cx,-.323,1.05),(.52,.07,1.68),'wood_light')
   for i in range(3):m.box('door_vertical_plank_seam',(cx+(i-1)*.128,-.365,1.05),(.014,.007,1.54),'wood_dark')
   m.frame('door_inset_trim',.46,1.60,(cx,-.364,1.05),.041,.02,'walnut')
   m.cyl('door_pull', (side*.10,-.40,1.05),.025,.063,'brass','y',12)
   m.box('keyhole',(side*.10,-.431,1.0),(.014,.004,.025),'steel_dark')
  else:
   # 90deg open toward viewer, side-mounted doors
   x=side*.58
   m.box('open_door_panel',(x,-.60,1.05),(.075,.52,1.68),'wood_light')
   m.box('open_door_stile',(x-side*.007,-.60,1.05),(.086,.46,1.55),'walnut_light')
   m.cyl('open_door_pull',(x-side*.025,-.82,1.05),.023,.06,'brass','x',10)
  for z in [.45,1.65]:
   m.box('hinge_leaf',(side*.578,-.32 if not open_state else -.38,z),(.025,.06,.125),'steel')
   m.cyl('hinge_pin',(side*.59,-.30,z),.011,.15,'brass',sections=8)
 return m

def power_station():
 m=Model('Portable power station')
 m.box('main_enclosure',(0,0,.33),(.71,.36,.58),'olive')
 m.box('top_recess',(0,0,.611),(.60,.29,.03),'olive_light')
 m.box('front_bezel',(0,-.191,.336),(.63,.025,.47),'steel_dark')
 m.box('control_panel',(0,-.207,.340),(.57,.011,.415),'charcoal')
 for x in [-.31,.31]:
  for z in [.137,.544]:m.cyl('panel_mount_screw',(x,-.222,z),.009,.01,'silver','y',8)
 m.box('LCD_outer',(0,-.220,.438),(.37,.012,.153),'steel')
 m.box('LCD_inner',(0,-.230,.437),(.323,.009,.117),'screen_dark')
 for i in range(5):
  m.box('battery_charge_segment',(-.12+i*.056,-.237,.437),(.044,.009,.053),'screen_glow' if i<4 else 'screen')
 m.box('display_readout',(0,-.238,.385),(.24,.005,.009),'aqua')
 for x in [-.19,0,.19]:
  m.cyl('output_socket_recess',(x,-.232,.230),.063,.016,'steel','y',14)
  m.cyl('output_socket_dark_center',(x,-.245,.230),.038,.006,'black','y',12)
 for x in [-.10,.10]:
  m.box('USB_port',(x,-.239,.146),(.072,.009,.020),'steel_light')
  m.box('USB_dark_slot',(x,-.249,.146),(.051,.006,.012),'black')
 m.cyl('on_off_button',(.26,-.239,.364),.029,.019,'red','y',12)
 # sturdy handle
 for x in [-.21,.21]:m.box('handle_upright',(x,0,.70),(.060,.067,.17),'graphite')
 m.box('handle_grip',(0,0,.790),(.49,.075,.058),'steel_dark')
 for x in [-.28,.28]:
  for y in [-.13,.13]:m.box('shock_foot',(x,y,.022),(.105,.07,.044),'black')
 # side ventilation slits
 for side in [-1,1]:
  for i in range(4):m.box('cooling_vent',(side*.363,-.075+i*.052,.39),(.007,.023,.115),'olive_dark')
 return m

def storm_shutters(open_state=False):
 m=Model('Storm shutters '+('stowed' if open_state else 'secured'))
 # two panels that together cover the whole 3.24 x 1.10 m window opening (inside the jambs,
 # sill and lintel of build_pixel_scene.py) with a little overlap; z centre 1.53
 PW,PH,CZ=1.62,1.14,1.53
 bottom=CZ-PH/2
 for side in (-1,1):
  if not open_state: center_x=side*PW/2; yy=-.08
  else: center_x=side*2.30; yy=-.08
  m.box('shutter_backing',(center_x,yy,CZ),(PW,.08,PH),'wood_dark')
  n=8
  for i in range(n):
   z=bottom+.04+(i+.5)*(PH-.08)/n
   m.box('horizontal_storm_slats',(center_x,yy-.048,z),(PW-.02,.055,(PH-.08)/n-.012),'wood_light' if i%2 else 'oak')
  for dx in [-(PW/2-.045),PW/2-.045]:m.box('side_framing',(center_x+dx,yy-.075,CZ),(.075,.070,PH+.04),'walnut')
  m.box('top_crossbar',(center_x,yy-.076,bottom+PH-.035),(PW-.06,.065,.073),'walnut')
  m.box('bottom_crossbar',(center_x,yy-.076,bottom+.035),(PW-.06,.065,.074),'walnut')
  m.box('center_reinforcement',(center_x,yy-.11,CZ-.02),(PW-.08,.045,.105),'wood_dark')
  for z in [bottom+.22,bottom+PH-.22]:
   hinge_x=center_x+side*(PW/2-.005)
   m.box('heavy_hinge',(hinge_x,yy-.13,z),(.16,.05,.135),'steel')
   m.cyl('steel_hinge_bolt',(hinge_x,yy-.16,z),.025,.035,'brass','y')
  m.box('sliding_latch',(center_x-side*(PW/2-.21),yy-.16,CZ),(.21,.045,.06),'steel_dark')
  m.cyl('latch_rivet',(center_x-side*(PW/2-.21),yy-.19,CZ),.021,.017,'steel_light','y')
 return m

def sandbags():
 # Stacked sandbags under the window. The second row's left bag plugs a hole in the wall behind it
 # (build_pixel_scene.py's 'wall_hole'), so the top row sits to the right, clear of it. That bag's
 # parts are 'loose_bag_*', built here in the plugged spot; the game starts with it thrown up on top
 # of the pile, so the storm runs in, and the player drops it back (scripts/room/leak.gd).
 m=Model('Stacked sandbag flood barrier')
 rows=[[-.94,-.47,0,.47,.94],[-.61,-.14,.33,.80],[.095,.565]]
 for level,xs in enumerate(rows):
  for k,x in enumerate(xs):
   y=-.01 + (k%2)*.019
   z=.12+level*.19
   tint=['canvas','canvas_light','canvas_dark','canvas','cream_shadow'][(k+level*2)%5]
   pre='loose_bag_' if (level,k)==(1,0) else ''
   body=trimesh.creation.icosphere(subdivisions=1,radius=1)
   body.apply_scale([.259,.175,.112])
   body.apply_translation([x,y,z])
   m.add(body,pre+'stuffed_burlap_bag',tint)
   # stitch/seam across forward face
   m.box(pre+'stitched_upper_edge',(x,-.137,z+.022),(.39,.012,.012),'canvas_dark')
   for sx in [-.16,-.08,0,.08,.16]:
    m.box(pre+'seam_cross_stitch',(x+sx,-.15,z+.022),(.008,.012,.019),'wood_pale')
   if k%3==0:
    m.sphere(pre+'tied_sack_knot',(x+.255,.0,z),(.041,.044,.032),'canvas_dark',1)
 return m

def water_filter():
 # A powered UV water purifier on a low pallet under the window. Rain blowing in through the open
 # window runs off a gutter on the sill (build_pixel_scene.py's 'rain_catcher_*') and down a hose into
 # 'uv_inlet_port'; it passes a sediment cartridge, an activated-carbon cartridge and a UV-C lamp
 # (UV kills what lives in it; the cartridges take out grit, smoke and organics), and runs out of a
 # tube into a 20 L jerrycan on the floor ('jug_*', the game's 'jug' group; 'jug_water' is the level
 # showing through its side, 'filter_drip' the drop falling from the tube). 'uv_lamp' is the lamp's
 # viewing window, lit while it runs. Its power cord runs from 'uv_cord_exit' to the power station
 # (laid by build_pixel_scene.py). Rainwater is nature's distilled water, so this comes out near pure.
 m=Model('UV water purifier with a jerrycan')
 PT=.1425                                      # pallet top
 for x in [-.24,0,.24]:m.box('pallet_stringer',(x,0,.06),(.05,.44,.09),'wood_dark')
 for k in range(4):m.box('pallet_slat',(0,-.165+k*.11,PT-.0125),(.56,.085,.025),'wood' if k%2 else 'wood_light')
 for y in [-.18,.18]:m.box('pallet_base_board',(0,y,.0075),(.56,.08,.015),'wood_dark')
 # the mounting board at the back of the pallet
 m.box('uv_board',(0,.17,PT+.33),(.52,.03,.66),'wood')
 m.box('uv_board_edge',(0,.15,PT+.665),(.54,.06,.02),'wood_dark')
 # two cartridge housings: sediment (white core) and carbon (black core)
 for x,core,tag in [(-.12,'off_white','sediment'),(.04,'charcoal','carbon')]:
  m.cyl(f'uv_{tag}_housing',(x,.08,PT+.43),.058,.26,'glass',sections=14)
  m.box(f'uv_{tag}_core',(x,.08-.061,PT+.43),(.05,.006,.2),core)
  m.cyl(f'uv_{tag}_cap',(x,.08,PT+.575),.064,.035,'navy',sections=14)
  m.cyl(f'uv_{tag}_bowl_ring',(x,.08,PT+.31),.062,.016,'navy',sections=14)
 m.rod('uv_pipe_between',(-.12,.08,PT+.60),(.04,.08,PT+.60),.012,'steel_light')
 m.rod('uv_pipe_inlet',(-.12,.08,PT+.60),(-.12,.08,PT+.68),.012,'steel_light')
 m.cyl('uv_inlet_port',(-.12,.08,PT+.69),.018,.02,'black',sections=10)
 # the UV sterilizer: a steel tube along the bottom, its lamp's little viewing window, its ballast
 uz=PT+.17
 m.cyl('uv_tube',(0,.07,uz),.042,.36,'silver','x',14)
 for x in [-.18,.18]:m.cyl('uv_tube_cap',(x,.07,uz),.048,.03,'steel_dark','x',14)
 m.box('uv_window_bezel',(.02,.07-.045,uz),(.08,.008,.03),'black')
 m.box('uv_lamp',(.02,.07-.05,uz),(.06,.006,.018),'screen_glow')
 m.rod('uv_pipe_down',(.04,.08,PT+.30),(.04,.08,uz+.04),.012,'steel_light')
 m.box('uv_ballast',(.19,.10,PT+.42),(.08,.05,.13),'steel_light')
 m.box('uv_ballast_label',(.19,.074,PT+.45),(.05,.004,.03),'off_white')
 m.cyl('uv_cord_exit',(.235,.10,PT+.37),.01,.016,'black','x',8)
 m.rod('uv_ballast_lead',(.19,.10,PT+.355),(.14,.07,uz+.03),.008,'black')
 # out of the tube's left end, up and over to the jerrycan's neck
 JX,ty,JH=-.50,-.03,.32                        # the jerrycan: centre x, centre y, body height
 nx=JX-.06                                     # its neck, toward the left
 m.rod('uv_outlet',(-.195,.07,uz),(-.26,.03,uz+.12),.011,'black')
 m.rod('uv_outlet',(-.26,.03,uz+.12),(nx,ty,.46),.011,'black')
 m.rod('uv_outlet',(nx,ty,.46),(nx,ty,.415),.011,'black')
 m.box('filter_drip',(nx,ty,.398),(.012,.012,.014),'aqua')
 # ---- the jerrycan on the floor under the tube: pale plastic, its water showing through the side
 m.box('jug_body',(JX,ty,JH/2+.004),(.24,.15,JH),'off_white')
 m.box('jug_rib',(JX,ty-.077,JH*.5),(.20,.004,.012),'cream_shadow')
 m.box('jug_shoulder',(JX+.03,ty,JH+.012),(.16,.12,.02),'off_white')
 m.box('jug_handle',(JX+.05,ty,JH+.05),(.11,.03,.026),'off_white')
 for x in [JX+.005,JX+.095]:m.box('jug_handle_post',(x,ty,JH+.03),(.016,.03,.04),'off_white')
 m.cyl('jug_neck',(nx,ty,JH+.02),.026,.04,'off_white',sections=10)
 m.cyl('jug_cap',(JX-.12,ty-.09,.012),.028,.02,'navy',sections=10)
 m.box('jug_water',(JX,ty-.078,.014+(JH-.05)/2),(.19,.006,JH-.05),'aqua')
 return m

def salt_bag():
 # An open 25 kg sack of reef salt mix (sea salts with the magnesium, calcium and carbonates that
 # hold seawater's pH up), its top rolled down and a scoop stuck in. The salt cakes in the cabin's
 # damp air: the game shows the crust lumps ('salt_crust_*') as it does (scripts/room/salt_bag.gd).
 m=Model('Open sack of reef salt mix')
 W,D,H=.40,.27,.48
 m.box('salt_sack',(0,0,H/2),(W,D,H),'off_white')
 m.box('salt_sack_base',(0,0,.03),(W+.02,D+.02,.06),'cream_shadow')
 for z in [.16,.34]:m.box('salt_sack_weave',(0,-D/2-.002,z),(W,.004,.008),'cream_shadow')
 m.box('salt_sack_band',(0,-D/2-.003,H*.6),(W,.006,.10),'navy')
 m.box('salt_sack_label',(0,-D/2-.006,H*.6),(.17,.004,.06),'#f2f0e8')
 m.box('salt_sack_label_text',(0,-D/2-.008,H*.6+.008),(.12,.004,.012),'navy')
 m.box('salt_sack_label_text',(-.02,-D/2-.008,H*.6-.014),(.08,.004,.008),'aqua')
 m.box('salt_sack_wave',(0,-D/2-.003,H*.36),(W*.8,.006,.02),'aqua')
 # the top rolled down into a fat cuff
 m.box('salt_sack_cuff',(0,-D/2-.01,H-.02),(W+.03,.03,.05),'cream')
 m.box('salt_sack_cuff',(0,D/2+.01,H-.02),(W+.03,.03,.05),'cream')
 for x in [-W/2-.01,W/2+.01]:m.box('salt_sack_cuff',(x,0,H-.02),(.03,D+.03,.05),'cream')
 # the salt inside: a white heap, and the lumps a damp cabin crusts it into
 m.sphere('salt_heap',(0,0,H-.012),(W*.44,D*.42,.045),'#f2f0e8',2)
 m.sphere('salt_crust_a',(-.09,-.04,H+.018),(.06,.045,.03),'cream_shadow',1)
 m.sphere('salt_crust_b',(.06,.05,H+.02),(.07,.05,.032),'canvas_light',1)
 m.sphere('salt_crust_c',(-.01,-.07,H+.022),(.05,.04,.028),'cream_shadow',1)
 # a red plastic scoop stuck in it
 m.rod('salt_scoop_handle',(.11,.02,H+.02),(.19,.07,H+.17),.012,'red')
 m.cyl('salt_scoop_cup',(.10,.015,H+.012),.045,.05,'red',sections=10)
 return m

def weather_instruments():
 m=Model('Wall mounted instruments')
 # hanging board, bottom 1.32 top 1.9
 m.box('oak_mounting_board',(0,.032,1.58),(.98,.09,.54),'walnut')
 m.box('weather_station_face',(0,-.022,1.58),(.91,.03,.48),'wood_light')
 for x in [-.43,.43]:
  for z in [1.37,1.79]:m.cyl('panel_wood_screw',(x,-.046,z),.012,.011,'brass','y',8)
 # circle dials in x-z plane, face points toward -Y
 for idx,xc in enumerate([-.25,.085]):
  zc=1.59
  m.cyl('analog_gauge_metal_rim',(xc,-.063,zc),.161,.041,'brass','y',24)
  m.cyl('analog_dial_face',(xc,-.086,zc),.132,.009,'off_white','y',24)
  for t in range(11):
   a=math.radians(-140+t*28)
   x=xc+.104*math.sin(a); z=zc+.104*math.cos(a)
   m.rod('radial_tick',(x-.011*math.sin(a),-.095,z-.011*math.cos(a)),
         (x+.011*math.sin(a),-.095,z+.011*math.cos(a)),.0035,'graphite',6)
  angle=(-.48 if idx==0 else .30)
  m.rod('dark_gauge_pointer',(xc,-.100,zc),(xc+.087*math.sin(angle),-.100,zc+.087*math.cos(angle)),.010,'steel_dark')
  m.cyl('center_needle_hub',(xc,-.108,zc),.018,.019,'brass','y',10)
 # long thermometer
 m.box('thermo_backing',(.355,-.072,1.59),(.13,.035,.364),'steel_dark')
 m.box('thermo_white_scale',(.355,-.095,1.59),(.080,.010,.308),'off_white')
 m.box('mercury_tube',(.34,-.106,1.59),(.016,.009,.245),'glass')
 m.box('mercury_fill',(.34,-.114,1.53),(.014,.011,.12),'red')
 m.sphere('thermometer_bulb',(.34,-.114,1.464),(.026,.015,.026),'red',1)
 for i in range(6):
  zz=1.485+i*.043
  m.box('thermometer_scale_mark',(.369,-.107,zz),(.021,.007,.006),'steel_dark')
 return m

def single_crate(m,tag,center,dim,open_top=False):
 cx,cy,z0=center
 w,d,h=dim
 # bottom and inner cavity wall
 m.box(tag+'_bottom',(cx,cy,z0+.045),(w,d,.09),'wood_dark')
 if not open_top:m.box(tag+'_lid',(cx,cy,z0+h-.045),(w,d,.09),'oak')
 for ysign in [-1,1]:
  y=cy+ysign*(d/2-.024)
  for i in range(4):
   zh=z0 + (i+.5)*(h-.12)/4+.06
   m.box(tag+'_front_back_plank',(cx,y,zh),(w-.055,.056,(h-.14)/4-.012),'oak_alt' if i%2 else 'wood_light')
 for xsign in [-1,1]:
  x=cx+xsign*(w/2-.03)
  for i in range(3):
   zh=z0+(i+.5)*(h-.1)/3+.05
   m.box(tag+'_side_plank',(x,cy,zh),(.065,d-.06,(h-.13)/3-.014),'wood')
 for xsign in [-1,1]:
  for ysign in [-1,1]:
   x=cx+xsign*(w/2-.05); y=cy+ysign*(d/2-.05)
   m.box(tag+'_metal_corner',(x,y,z0+h/2),(.070,.070,h),'wood_dark')
   for zz in [z0+.12,z0+h-.11]:
    m.cyl(tag+'_corner_rivet',(x, y-ysign*.043,zz),.011,.011,'brass','y',8)
 # diagonal brace at front
 m.rod(tag+'_diagonal_reinforcement',(cx-w*.36,cy-d*.5-.028,z0+.09),
       (cx+w*.36,cy-d*.5-.028,z0+h-.10),.022,'wood_dark')
 if open_top:
  for xx,color in [(-.19,'metal'),(-.01,'red'),(.19,'olive')]:
   m.cyl(tag+'_food_tin',(cx+xx,cy,z0+h-.05),.077,.31,color,sections=12)
   m.cyl(tag+'_food_tin_lid',(cx+xx,cy,z0+h+.113),.080,.014,'silver',sections=12)

def crates():
 m=Model('Emergency supply crates')
 single_crate(m,'bottom_left',(-.45,.045,0),(.74,.54,.52),False)
 single_crate(m,'bottom_right',(.40,.035,0),(.70,.55,.43),True)
 single_crate(m,'top_crate',(-.33,.060,.52),(.52,.43,.36),False)
 return m

def lantern():
 m=Model('Emergency kerosene lantern')
 m.cyl('lantern_foot',(0,0,.035),.145,.067,'steel_dark',sections=16)
 m.cone('fuel_reservoir',(0,0,.126),.125,.104,.13,'olive_dark',sections=16)
 m.ring('base_brass_trim',(0,0,.19),.12,.093,.03,'brass',sections=16)
 # glowing glass chimney solid for silhouette; bronze outer cage
 m.cyl('glass_lantern_chamber',(0,0,.34),.087,.275,'glass',sections=12)
 m.cyl('interior_flame_glow',(0,0,.29),.036,.127,'yellow',sections=8)
 m.cone('burner_flame',(0,0,.367),.028,0.001,.096,'orange',sections=8)
 m.ring('chamber_lower_guard',(0,0,.215),.11,.083,.026,'steel_dark',sections=16)
 m.ring('chamber_top_guard',(0,0,.475),.11,.075,.033,'steel_dark',sections=16)
 for a in [0,math.pi/2,math.pi,math.pi*1.5]:
  x=.104*math.cos(a); y=.104*math.sin(a)
  m.rod('wire_protective_guard',(x,y,.226),(x,y,.485),.013,'steel_dark')
 m.cone('chimney',(0,0,.54),.125,.087,.115,'olive_dark',sections=12)
 m.cyl('vent_cap',(0,0,.610),.111,.043,'graphite',sections=12)
 # C shaped carrying handle as connected segments
 handle=[(-.115,0,.59),(-.15,0,.75),(-.09,0,.81),(0,0,.83),(.09,0,.81),(.15,0,.75),(.115,0,.59)]
 for i in range(len(handle)-1):m.rod('foldable_arched_handle',handle[i],handle[i+1],.015,'steel')
 m.cyl('brightness_knob',(.153,-.06,.128),.035,.038,'brass','x',12)
 return m

def flashlight():
 m=Model('Battery-powered flashlight')
 # length on X, solid glass lens facing +X, slight downward angle not necessary
 m.cyl('main_flashlight_body',(0,0,.102),.087,.43,'graphite','x',sections=12)
 m.cyl('tail_cap',(-.225,0,.102),.099,.055,'steel_dark','x',sections=12)
 m.cone('torch_head_flared',(.255,0,.102),.088,.143,.19,'olive_dark','x',sections=12)
 m.ring('lens_metal_bezel',(.358,0,.102),.148,.12,.049,'steel_light','x',sections=16)
 m.cyl('yellowish_lens',(.385,0,.102),.119,.011,'screen_glow','x',sections=16)
 m.cyl('central_emitter',(.396,0,.102),.042,.016,'off_white','x',sections=16)
 for x in [-.15,-.105,-.06,-.015,.03,.075]:
  m.ring('rubber_grip_rib',(x,0,.102),.090,.086,.013,'steel_dark','x',sections=12)
 m.box('rubber_power_button',(0,0,.196),(.10,.09,.026),'red')
 m.box('wrist_strap_anchor',(-.26,0,.1),(.044,.043,.06),'steel')
 return m

def battery_charger():
 # two 12 V lead-acid batteries standing in a charging dock. The first battery's parts are
 # 'leadacid_*' (the game's 'battery' group, picked up for the radio), the second's 'leadacid2_*'
 # (the 'battery2' group: a spare, e.g. for the tank's aerator); the dock's are 'charger_*' and stay put.
 # The dock stands on a supply crate. Its 'charge_led' blinks green while charging and holds green once full
 # (scripts/room/ambience.gd). Its mains cord to the power station is laid in the room by
 # build_pixel_scene.py, from 'charger_cord_exit' to the station's socket.
 m=Model('Lead-acid batteries on a charging dock')
 TW,TD,TH=.69,.27,.03                          # dock tray
 BXS=[('leadacid_',-.20),('leadacid2_',.075)]  # each battery's part prefix and centre x, left of the charger
 # ---- dock
 m.box('charger_tray',(0,0,TH/2),(TW,TD,TH),'steel_dark')
 for x in [-TW/2+.03,TW/2-.03]:
  for y in [-TD/2+.03,TD/2-.03]:m.box('charger_foot',(x,y,.004),(.04,.04,.008),'black')
 # a low cradle round each battery: front lip, back lip and the left rail
 BW,BD=.25,.17                                 # battery footprint
 for _,bx in BXS:
  m.box('charger_cradle_front',(bx,-BD/2-.012,TH+.022),(BW+.03,.016,.044),'olive_dark')
  m.box('charger_cradle_back',(bx,BD/2+.012,TH+.022),(BW+.03,.016,.044),'olive_dark')
  m.box('charger_cradle_side',(bx-BW/2-.012,0,TH+.022),(.016,BD+.04,.044),'olive_dark')
 # the charger itself, a box on the tray's right end in the power station's olive
 ux,uw,ud,uh=.288,.095,.21,.20
 m.box('charger_body',(ux,.01,TH+uh/2),(uw,ud,uh),'olive')
 m.box('charger_body_cap',(ux,.01,TH+uh+.008),(uw+.01,ud+.01,.016),'olive_dark')
 fy=.01-ud/2
 m.box('charger_face',(ux,fy-.004,TH+uh*.56),(uw-.02,.008,uh*.7),'charcoal')
 m.box('charger_led_bezel',(ux,fy-.009,TH+uh*.78),(.044,.006,.034),'black')
 m.box('charge_led',(ux,fy-.013,TH+uh*.78),(.028,.006,.02),'screen_glow')
 m.box('charger_label',(ux,fy-.009,TH+uh*.48),(.05,.004,.026),'off_white')
 m.box('charger_label_bolt',(ux,fy-.012,TH+uh*.48),(.012,.004,.02),'red')
 for k in range(3):m.box('charger_vent',(ux,fy-.009,TH+uh*.22+k*.016),(.05,.004,.006),'black')
 # where the mains cord leaves (build_pixel_scene.py runs it to the power station)
 m.cyl('charger_cord_exit',(ux+uw/2+.008,.04,TH+.03),.012,.018,'black','x',10)
 # ---- the batteries: a deep-cycle type, pale polypropylene case under a dark lid
 for P,bx in BXS:
  z0=TH+.004
  CH,LH=.165,.024                               # case and lid heights
  m.box(P+'case',(bx,0,z0+CH/2),(BW,BD,CH),'cream')
  m.box(P+'lid',(bx,0,z0+CH+LH/2),(BW+.006,BD+.006,LH),'charcoal')
  m.box(P+'lid_step',(bx,.02,z0+CH+LH+.006),(BW*.62,BD*.55,.012),'charcoal')
  # six cell vent caps in a row on the raised step
  for k in range(6):
   m.cyl(P+'vent_cap',(bx-.06+k*.024,.02,z0+CH+LH+.016),.008,.008,'black','z',8)
  # terminal posts at the front corners: lead posts in red (+) and black (-) collars
  tz=z0+CH+LH
  for side,col in [(1,'red'),(-1,'black')]:
   x=bx+side*(BW/2-.032)
   m.cyl(P+'terminal_collar',(x,-.045,tz+.006),.019,.012,col,'z',12)
   m.cyl(P+'terminal_post',(x,-.045,tz+.022),.011,.024,'silver','z',10)
  # + and - marks beside the posts
  px=bx+BW/2-.07
  m.box(P+'mark_plus',(px,-.05,tz+.001),(.022,.006,.002),'red_light')
  m.box(P+'mark_plus',(px,-.05,tz+.001),(.006,.022,.002),'red_light')
  m.box(P+'mark_minus',(bx-BW/2+.07,-.05,tz+.001),(.022,.006,.002),'steel_light')
  # carry strap across the lid
  for x in [bx-.085,bx+.085]:m.box(P+'strap_lug',(x,.05,tz+.012),(.016,.016,.024),'black')
  m.box(P+'strap',(bx,.05,tz+.03),(.186,.016,.012),'black')
  # yellow warning label on the front: a red band and two lines of text
  ly=-BD/2-.002
  m.box(P+'label',(bx,ly,z0+CH*.55),(.2,.004,.088),'yellow')
  m.box(P+'label_band',(bx,ly-.002,z0+CH*.55+.03),(.2,.004,.018),'red')
  for k,w in enumerate([.12,.08]):m.box(P+'label_text',(bx-.04+w/2,ly-.002,z0+CH*.5-k*.022),(w,.004,.008),'black')
  # moulded ribs down each end, where the cell walls are
  for side in [-1,1]:
   for k in range(3):m.box(P+'rib',(bx+side*(BW/2+.003),-.05+k*.05,z0+CH*.48),(.006,.012,CH*.8),'cream_shadow')
 # up on a supply crate, so it stands clear of the floor at the bottom of the screen. Added last,
 # so the parts above keep their numbered material names (ambience.gd finds mat_charge_led_*).
 SZ=.40
 for g in m.scene.geometry.values():g.apply_translation([0,0,SZ])
 single_crate(m,'charger_stand',(0,0,0),(.75,.33,SZ),False)
 return m

BUILDERS = [
 ('01_wooden_workbench',workbench),
 ('02_emergency_weather_radio',radio),
 ('03_supply_cabinet_closed',cabinet),
 ('04_portable_power_station',power_station),
 ('05_storm_shutters_closed',storm_shutters),
 ('06_sandbag_flood_barrier',sandbags),
 ('07_uv_water_filter',water_filter),
 ('08_wall_weather_instruments',weather_instruments),
 ('09_supply_crates',crates),
 ('10_emergency_lantern',lantern),
 ('11_flashlight',flashlight),
 ('12_supply_cabinet_open',lambda: cabinet(True)),
 ('13_storm_shutters_stowed',lambda: storm_shutters(True)),
 ('14_microfiche_reader',microfiche_reader),
 ('15_battery_charger',battery_charger),
 ('16_reef_salt_bag',salt_bag),
]

if __name__=='__main__':
 bounds={}
 for name,builder in BUILDERS:
  ob=builder()
  ob.export(name)
  bounds[name]={'parts':ob.seq,'bounds':ob.scene.bounds.tolist()}
 (ROOT/'asset_manifest.json').write_text(json.dumps({
  'orientation':'Z up, front toward -Y, meters',
  'format':'binary glTF 2.0 (GLB), mesh and materials included',
  'assets':bounds},indent=2))
