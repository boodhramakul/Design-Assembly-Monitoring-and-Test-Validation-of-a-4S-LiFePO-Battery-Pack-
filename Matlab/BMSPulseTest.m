function bms_pulse_test2()
% ===== Test 2: Pulse test (OFF 20s / ON 5s, 20 pulses) =====
% Purpose: capture voltage sag + recovery dynamics (good for RC/Thevenin modeling)
%
% Output:
% - CSV log: bms_pulse2_YYYYmmdd_HHMMSS.csv
% - Plots: pack V/current, cell voltages, imbalance

port = "COM3";
baud = 115200;

tOff = 20;        % seconds
tOn  = 5;         % seconds
nPulses = 20;

clear s
s = serialport(port, baud);
configureTerminator(s, "LF");
flush(s);

disp("TEST 2 (Pulse) ready.");
disp("Resistor must be connected to P+/P- (through switch or plug/unplug).");
disp("You will be prompted for each ON/OFF action.");

log = table();
lastInfo = [];
phase = strings(0,1);

% ---------- helper: read one decoded pair (R03+R04) ----------
    function [info, cellsV] = readPair(timeoutSec)
        t0 = tic;
        info = [];
        cellsV = [];
        while toc(t0) < timeoutSec
            line = strtrim(readline(s));
            line = stripToRxx(line);

            if startsWith(line,"R03:")
                b = hexLineToBytes(extractAfter(line,"R03:"));
                tmp = decodeR03(b);
                if ~isempty(tmp), lastInfo = tmp; end

            elseif startsWith(line,"R04:") && ~isempty(lastInfo)
                b = hexLineToBytes(extractAfter(line,"R04:"));
                cells_mV = decodeR04(b);
                if isempty(cells_mV), continue; end
                cellsV = (cells_mV/1000);
                cellsV(end+1:4)=NaN;
                info = lastInfo;
                return;
            end
        end
        error("Timeout waiting for R03/R04 pair. Check ESP32 output.");
    end

% ---------- helper: append one row ----------
    function appendRow(nowT, info, cellsV, ph)
        imb_mV = (max(cellsV)-min(cellsV))*1000;
        temps = info.tempsC(:)'; temps(end+1:3)=NaN;

        row = table(nowT, ph, info.packV, info.currentA, info.soc, ...
            temps(1), temps(2), temps(3), ...
            cellsV(1), cellsV(2), cellsV(3), cellsV(4), imb_mV, ...
            'VariableNames', {'time','phase','packV','currentA','SOC','temp1C','temp2C','temp3C', ...
                              'cell1V','cell2V','cell3V','cell4V','imbalance_mV'});
        log = [log; row]; %#ok<AGROW>
        phase(end+1,1) = ph; %#ok<AGROW>
    end

% ---------- start ----------
disp("Ensure LOAD is OFF.");
input("Press ENTER to start...", "s");

for k = 1:nPulses
    fprintf("\nPulse %d/%d: OFF for %ds\n", k, nPulses, tOff);
    tStart = datetime("now");
    while seconds(datetime("now") - tStart) < tOff
        [info, cellsV] = readPair(5);
        appendRow(datetime("now"), info, cellsV, "OFF");
    end

    fprintf("Pulse %d/%d: SWITCH LOAD ON now (hold %ds)\n", k, nPulses, tOn);
    input("Press ENTER immediately AFTER turning ON...", "s");

    tStart = datetime("now");
    while seconds(datetime("now") - tStart) < tOn
        [info, cellsV] = readPair(5);
        appendRow(datetime("now"), info, cellsV, "ON");
    end

    fprintf("SWITCH LOAD OFF now.\n");
    input("Press ENTER immediately AFTER turning OFF...", "s");
end

% ---------- save CSV ----------
ts = datestr(datetime("now"),"yyyymmdd_HHMMSS");
csvName = "bms_pulse2_" + ts + ".csv";
writetable(log, csvName);
fprintf("\nSaved log: %s\n", csvName);

% ---------- plots ----------
makePlots(log);

% ---------- recovery metric (optional) ----------
% simple recovery: average voltage 1s after OFF minus immediate voltage at OFF moment
disp("Test 2 complete.");

end

% ===================== decoding helpers =====================

function line = stripToRxx(line)
    p = strfind(line,"R03:");
    if ~isempty(p), line = extractAfter(line,p(1)-1); return; end
    p = strfind(line,"R04:");
    if ~isempty(p), line = extractAfter(line,p(1)-1); end
end

function bytes = hexLineToBytes(hexstr)
    parts = split(strtrim(string(hexstr)));
    parts(parts=="") = [];
    bytes = uint8(hex2dec(parts));
end

function out = decodeR03(frame)
    out = [];
    if numel(frame) < 10, return; end
    if frame(1)~=hex2dec("DD") || frame(end)~=hex2dec("77"), return; end
    if frame(2)~=hex2dec("03") || frame(3)~=0, return; end
    len = frame(4);
    if len ~= hex2dec("26"), return; end

    payload = frame(5:4+len);
    u16 = @(i) uint16(payload(i))*256 + uint16(payload(i+1));

    out.packV = double(u16(1))/100;

    raw_i16 = typecast(uint16(u16(3)), "int16");
    I_A = double(raw_i16)/100;
    out.currentA = abs(I_A);           % discharge shown positive
    if out.currentA < 0.005, out.currentA = 0; end

    dateWord = u16(11);
    day   = bitand(dateWord,31);
    month = bitand(bitshift(dateWord,-5),15);
    year  = 2000 + bitshift(dateWord,-9);
    out.prodDate = datetime(year,month,day);

    out.soc = double(payload(20));
    out.ntcCount = double(payload(23));

    temps = zeros(1,out.ntcCount);
    base = 24;
    for k=1:out.ntcCount
        val = double(u16(base + (k-1)*2));
        temps(k) = val/10 - 273.15;
    end
    out.tempsC = temps;
end

function cells_mV = decodeR04(frame)
    cells_mV = [];
    if numel(frame) < 10, return; end
    if frame(1)~=hex2dec("DD") || frame(end)~=hex2dec("77"), return; end
    if frame(2)~=hex2dec("04") || frame(3)~=0, return; end
    len = frame(4);
    payload = frame(5:4+len);

    nCells = len/2;
    cells_mV = zeros(1,nCells);
    for i=1:nCells
        cells_mV(i) = double(uint16(payload(2*i-1))*256 + uint16(payload(2*i)));
    end
end

% ===================== plots =====================

function makePlots(log)
    figure("Name","Pack V and Current"); grid on; hold on;
    yyaxis left; plot(log.time, log.packV, "LineWidth", 1.2); ylabel("Pack V (V)");
    yyaxis right; plot(log.time, log.currentA, "LineWidth", 1.2); ylabel("Current (A)");
    xlabel("Time"); title("Pulse Test: Pack Voltage and Current");

    figure("Name","Cell Voltages"); grid on; hold on;
    plot(log.time, log.cell1V, "LineWidth", 1.2);
    plot(log.time, log.cell2V, "LineWidth", 1.2);
    plot(log.time, log.cell3V, "LineWidth", 1.2);
    plot(log.time, log.cell4V, "LineWidth", 1.2);
    legend("Cell1","Cell2","Cell3","Cell4","Location","best");
    xlabel("Time"); ylabel("Cell V (V)"); title("Pulse Test: Cell Voltages");

    figure("Name","Imbalance"); grid on; hold on;
    plot(log.time, log.imbalance_mV, "LineWidth", 1.2);
    xlabel("Time"); ylabel("Imbalance (mV)"); title("Pulse Test: Cell Imbalance");
end
