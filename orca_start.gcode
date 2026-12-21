; OBICO_AUTO_PAUSE=0
; 0 = monitor and alert only. Set to 1 before slicing to allow AI pauses.
;ESTIMATOR_ADD_TIME 480 Heating Up and Priming
SET_PRINT_STATS_INFO TOTAL_LAYER={total_layer_count}
G92 E0      ; Set extruder position to 0
M106 S0     ; Turn-off part cooling fan
M220 S100   ; Reset Feedrate
M221 S100   ; Reset Flowrate

G90
CLEAR_PAUSE
BED_MESH_CLEAR
SET_GCODE_OFFSET Z=0   ; no MOVE=1 here: axes may be unhomed after END_PRINT's M84
SOAK_WAIT STOP=1
; QGL / BED_MESH_CALIBRATE / START_PRINT macros heat the bed to at least this value
SET_GCODE_VARIABLE MACRO=_global_var VARIABLE=bed_mesh_calibrate_target_temp VALUE={bed_temperature_initial_layer_single}
G4 P2000

{if chamber_temperature[0] > 0 }
; It will only start chamber heater if chamber temp is set in the filament settings.
CHAMBER_HEAT_START TARGET={chamber_temperature[0]} DELTA=1
{endif}

; Adding the following line just to ensure SS knows the idle and starting temperatures
M104 S140

SET_HEATER_TEMPERATURE HEATER=extruder TARGET=140
SET_HEATER_TEMPERATURE HEATER=heater_bed TARGET={bed_temperature_initial_layer_single}
STATUS_HEATING
TEMPERATURE_WAIT SENSOR=heater_bed MINIMUM={bed_temperature_initial_layer_single-6}
TEMPERATURE_WAIT SENSOR=extruder MINIMUM=139

STATUS_HOMING
; First Home the X-Y axes
G28
M400 ; Wait for moves to finish
; STABLE_Z_HOME  ; instead of G28 Z

SET_GCODE_OFFSET Z=0 MOVE=1

; ROUGH_CLEAN

; Move around to release frame stress before QGL
;JERK_OFF

; QUAD GANTRY LEVEL
TEMPERATURE_WAIT SENSOR=heater_bed MINIMUM={bed_temperature_initial_layer_single-1}
STATUS_LEVELING
M117 QGL
QUAD_GANTRY_LEVEL

;G28 Z
;CLEAN_NOZZLE

STATUS_HOMING
M117 Homing Z after QGL


; BED_MESH_PROFILE LOAD=default_65C

; BED_MESH_CLEAR
STABLE_Z_HOME

STATUS_CALIBRATING_Z
; ____________________________________________________________________________________
EUCLID_PROBE_BEGIN_BATCH

; No BED_POSITION: z_calibration then uses bed_mesh zero_reference_position,
; the same point the adaptive mesh is normalized to.
CALIBRATE_Z

STATUS_HEATING
TEMPERATURE_WAIT SENSOR=heater_bed MINIMUM={ bed_temperature_initial_layer_single - 1.0 } MAXIMUM={ bed_temperature_initial_layer_single + 3 }
STATUS_READY

; Further increase extruder temperature while we are doing bed mesh.
{if filament_type[0] == "ABS" or filament_type[0] == "PLA" }
SET_HEATER_TEMPERATURE HEATER=extruder TARGET={nozzle_temperature_initial_layer[0] - 70}
{endif}

; =============== Bed Mesh Stuff =====================
; Always pass ‘ADAPTIVE_MARGIN=0’ because Orca has already handled ‘adaptive_bed_mesh_margin’ internally
STATUS_MESHING
M117 Creating Bed Mesh
BED_MESH_CALIBRATE mesh_min={first_layer_print_min[0]},{first_layer_print_min[1]} mesh_max={first_layer_print_max[0]},{first_layer_print_max[1]} ADAPTIVE_MARGIN=0 ALGORITHM=bicubic ADAPTIVE=1 PROFILE="live-adaptive"
BED_MESH_PROFILE   SAVE="live-adaptive"   ; required: ADAPTIVE=1 meshes are not auto-saved under PROFILE=
BED_MESH_PROFILE   LOAD="live-adaptive"
; =====================================================

EUCLID_PROBE_END_BATCH
; ____________________________________________________________________________________
ASSERT_PROBE_STOWED


{if nozzle_diameter[0] == 0.4}
    {if curr_bed_type=="Textured PEI Plate"}
    SET_GCODE_OFFSET Z_ADJUST=-0.0005 MOVE=1
    REPORT_Z_OFFSET
    {else}
    SET_GCODE_OFFSET Z_ADJUST=-0.01 MOVE=1
    REPORT_Z_OFFSET
    {endif}
; ===================================================================================
{elsif nozzle_diameter[0] == 0.5}
    {if curr_bed_type=="Textured PEI Plate"}
    SET_GCODE_OFFSET Z_ADJUST=0.01 MOVE=1
    REPORT_Z_OFFSET
    {else}
    SET_GCODE_OFFSET Z_ADJUST=-0.022 MOVE=1
    REPORT_Z_OFFSET
    {endif}
; ===================================================================================
{elsif nozzle_diameter[0] == 0.6}
    {if curr_bed_type=="Textured PEI Plate"}
    SET_GCODE_OFFSET Z_ADJUST=0.01 MOVE=1
    REPORT_Z_OFFSET
    {else}
    SET_GCODE_OFFSET Z_ADJUST=-0.022 MOVE=1
    REPORT_Z_OFFSET
    {endif}
; ===================================================================================
{endif}

; ===================================================================================
; Sometimes the z_calibration gets a bit off when the bed is hot, so we will adjust it down a bit for the first layer if the bed temp is high.
; typically around 0.05mm for 110C
{if bed_temperature_initial_layer_single > 90}
    {if curr_bed_type=="Textured PEI Plate"}
    SET_GCODE_OFFSET Z_ADJUST=0.0 MOVE=1
    REPORT_Z_OFFSET
    M118 Adjusting Z for hot bed by 0.0mm
    {else}
    SET_GCODE_OFFSET Z_ADJUST=0.0 MOVE=1
    REPORT_Z_OFFSET
    {endif}
{endif}
; ===================================================================================

START_PRINT EXTRUDER_TEMP=[nozzle_temperature_initial_layer] BED_TEMP={bed_temperature_initial_layer_single} SOAK_MINUTE=0 HEATSOAK=0 PARK_Z=0.6

; ================================ DEFAULT MESH ================================
; The live-adaptive mesh only covers the print area; outside it Klipper uses the
; nearest edge value. The full default mesh covers the purge corner, so use it
; for purge/prime and switch back to "live-adaptive" just before the print.
{if bed_temperature_initial_layer_single > 90}
BED_MESH_PROFILE LOAD=default_105C
{else}
BED_MESH_PROFILE LOAD=default_65C ; Wham smooth
{endif}

STATUS_HEATING
SET_HEATER_TEMPERATURE HEATER=heater_bed TARGET={bed_temperature_initial_layer_single}
SET_HEATER_TEMPERATURE HEATER=extruder TARGET={nozzle_temperature_initial_layer[0]}
M109 S{nozzle_temperature_initial_layer[0]}      ; wait: -0.5/+1 °C (my-macros.cfg override)
M190 S{bed_temperature_initial_layer_single}     ; wait: -1/+3 °C

; Known purge position, independent of where START_PRINT left the toolhead
G90
M83
G1 Z2 F600
G1 X5 Y5 F9000
G1 Z0.6 F600

; Take a big dump then dance to detach it from nozzle
G1 E11.0 F140          ; ~5.6 mm³/s purge
G4 P2000
G1 Z0.1 F600           ; absolute
G1 X25.0 F20000        ; absolute (was +20 from X5)
M400
; Slightly retract while moving up
G91
M83
G1 E-0.200 Z5 F600
; Move +87, then come back down 5
G91
M83
G1 X87.000 F9000
G1 Z-5.000 F600
STATUS_PRINTING
; Start Prime line 1 (2 segments), still relative
G91
M83
G1 X87.000 E9.88 F1200 ; ~5.5 mm³/s
G1 X87.000 E8.92 F1200 ; ~4.9 mm³/s
G1 Y1 E0.16 F1200
; Prime line 2
;G1 X-87.000 E13.92 F1800
;G1 X-87.000 E20.88 F1800
;G1 Y1 E0.24 F1800
; Prime line 3
;G1 X87.000 E20.88 F1800
;G1 X87.000 E13.9

; Lift up and get ready to run the actual gcode from slicer
G1 E-0.200 Z1 F600

_CLIENT_LINEAR_MOVE Z={first_layer_height+ 0.6} F=1000 ABSOLUTE=1 ; Move Z up to avoid nozzle hitting the bed
G4 P50
; GO TO FIRST PRINT POINT
_CLIENT_LINEAR_MOVE X={first_layer_print_min[0]} Y={first_layer_print_min[1]} F=15000 ABSOLUTE=1
G1 E0.200 F600         ; matches the 0.2 retract above
; ================================ END DEFAULT MESH ================================

G90
BED_MESH_PROFILE LOAD="live-adaptive"
M400 ; Wait for moves to finish

