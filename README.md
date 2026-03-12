# Battery Pack Telemetry and Validation using JBD BMS, ESP32, MATLAB, and Simulink

## Project Overview
This project implements a small battery-pack validation workflow using a real 4S battery pack with a JBD/Jiabaida BMS.  
The BMS data is read via UART using an ESP32, decoded in MATLAB, and used for electrical characterization and first-order battery modeling.

The project includes:
- live BMS telemetry acquisition
- decoding of JBD protocol frames (0x03 and 0x04)
- step-load and pulse-load testing
- cell voltage and imbalance monitoring
- Rint model parameter identification and validation

## Objectives
The purpose of the project was to:
1. read real-time battery pack data from the BMS,
2. build a repeatable MATLAB-based test workflow,
3. characterize pack response under load,
4. estimate internal resistance from measured data,
5. validate a first-order Rint battery model.

## Hardware Setup
- 4S battery pack
- JBD / Jiabaida BMS
- ESP32 development board
- 20 Ω / 25 W resistor as load
- PC running MATLAB

### Wiring
- BMS TX -> ESP32 RX2 (GPIO16)
- BMS RX -> ESP32 TX2 (GPIO17)
- BMS GND -> ESP32 GND
- Load resistor connected across **P+ and P-** so that discharge current is measured through the BMS shunt

## Communication Protocol
The JBD BMS was polled over UART using:
- **0x03**: basic information / status
- **0x04**: cell voltages

Example request frames:
- `DD A5 03 00 FF FD 77`
- `DD A5 04 00 FF FC 77`

The ESP32 forwards the received frames to MATLAB in ASCII hex format.

## MATLAB Workflow
MATLAB scripts were used to:
- read the serial stream from the ESP32
- detect complete `R03` and `R04` frames
- decode pack voltage, current, SOC, temperatures, and cell voltages
- log measurement data to CSV
- run repeatable test procedures
- estimate model parameters
- validate the Rint model

## Tests Performed

### Test 1: Step-Load Test
Purpose:
- characterize steady voltage sag under load
- estimate pack internal resistance

Configuration:
- load OFF for 30 s
- load ON for 30 s
- 10 cycles
- load: 20 Ω / 25 W resistor

Outputs:
- pack voltage
- current
- cell voltages
- imbalance
- R0 estimate from each OFF->ON step

### Test 2: Pulse Test
Purpose:
- observe transient voltage response and recovery
- evaluate cell consistency during repeated short pulses

Configuration:
- load OFF for 20 s
- load ON for 5 s
- 20 pulses

Outputs:
- repeated pack voltage dips and recovery
- cell voltage pulse response
- imbalance during dynamic operation

## Key Results

### Step Test
- measured ON current: approximately 0.6–0.7 A
- expected current from Ohm's law: about 13.3 V / 20 Ω ≈ 0.665 A
- clear repeatable pack voltage sag during load application
- low cell imbalance during load

### Rint Identification
The internal resistance was estimated using:

`R0 ≈ ΔV / ΔI`

using pre/post averaging windows around each OFF->ON transition.

Results:
- **Median R0 = 0.0345 Ω**
- **Estimated OCV = 13.305 V**

### Rint Validation
The first-order Rint model used was:

`V_model = OCV - I * R0`

Validation against measured pack voltage produced:
- **RMSE = 0.0085 V**
- **Maximum absolute error = 0.0200 V**

This shows that the Rint model captures the dominant ohmic voltage drop well for the tested load range.

## Figures
### Test 1
![Pack Voltage and Current](figures/test1_pack_voltage_current.png)
![Cell Voltages](figures/test1_cell_voltages.png)
![Imbalance](figures/test1_imbalance.png)

### Test 2
![Pulse Test Cell Voltages](figures/test2_cell_voltages.png)
![Pulse Test Imbalance](figures/test2_imbalance.png)

### Rint Validation
![Rint Model vs Measured Voltage](figures/rint_model_vs_measured.png)
![Rint Error](figures/rint_error.png)

## Interpretation
The step-load and pulse-load tests showed that:
- the pack response is stable and repeatable,
- cell voltages remain closely matched under load,
- imbalance remains low,
- the extracted internal resistance is physically reasonable,
- a first-order Rint model is sufficient to describe the dominant steady-state voltage drop for this operating point.

## Limitations
- the applied load current was relatively low (~0.6–0.7 A)
- manual switching introduces small timing uncertainty
- BMS measurements are quantized and sampled at discrete time intervals
- the Rint model does not represent all dynamic effects in detail

## Next Steps
- repeat characterization at different SOC levels
- automate load switching for improved repeatability
- extend testing with higher current loads

## Repository Structure
- `firmware/` -> ESP32 UART polling code
- `matlab/` -> decoding, test automation, and Rint validation scripts
- `data/` -> sample CSV outputs
- `figures/` -> plots used in the report
- `report/` -> final internship report

## Authors
Ghoorah Hemshini
Boodhram Ritviksingh
## License
MIT
