% L-to-M sample rate converter design
% init version, LTL, 21 Nov 2025
% template,     LTL, 23 Noc 2025

clear all;
close all;
clc;

% decimation and interpolation factors
M= ; L= ;

% input sampling frequency
fS1 =  ;

% output sampling frequency
fS2 =  ;

% input test signal
x_n = 10000 * cos(2*pi*100/fS1*(0:0.02*fS1));

% upsample
x_n_upsampled = zeros(1, length(x_n) * L);
x_n_upsampled(1:L:end) = x_n;

%% determination of conventional filter H(z)

% filter magnitude response edges
fStop =  ;
fPass =  ;

dStop =  ;
dPass =  ;

% filter order
[nFirPM,fo,mo,w] = firpmord( [fPass fStop], [1 0], [dPass dStop], fS1*L);
fprintf('\n N_FIR=%d by Parks-McClellan\n', nFirPM);

% filter order multiple of M*L
nFirConv = ;
fprintf('\n N_FIR=%d as multiple of M*L\n\n', nFirConv);

% Parks-McClellan filter design
bFirConv = firpm(nFirConv ,fo,mo,w);

% bFirConv = (0:1:35); % test vector

freqAxisNorm=(0:4095)/8192;

H_z = freqz(bFirConv,1,2*pi*freqAxisNorm);

figure(1);
plot(freqAxisNorm*fS1*L,db(H_z)),grid
ylim([-55 5])

title(sprintf('Magnitude response of FIR filter for L=%d, M=%d in dB',L,M), 'Interpreter', 'latex');
xlabel('Frequency $f$ in Hz, Nyquist range', 'Interpreter', 'latex');
ylabel('$|H(e^{j\Omega})|$ in dB', 'Interpreter', 'latex');

figure(2);
y_m = L * filter(bFirConv, 1, x_n_upsampled);
plot((0:length(x_n)-1)./(fS1),x_n); hold on;
plot((0:length(y_m(1:M:end))-1)./(fS1*L/M),y_m(1:M:end));

title('input $x[n]$ output $y[n]$ conventional filter, at rates $f_{S1}$, $f_{S2}$', 'Interpreter', 'latex');
xlabel('time in ms', 'Interpreter', 'latex');
ylabel('amplitude $x[n]$, $y[n]$', 'Interpreter', 'latex');
axis([0 0.02 -10000 10000])

%% polyphase decomposition

% Initialize polyphase filter coefficients and filter delay chains (as cell arrays)
bFirPoly = cell(1,M*L);
firDelays = cell(1,M*L);

for jj = 1:M
    for kk = 1:L
        bFirPoly{1,jj + (kk-1)*M} = bFirConv(jj + (kk-1)*M : M*L:end);
    end
end

% mark polyphase branches with number of delay to be added
%                  H12,0 H12,1 etc.
addDlyInBranch = [0 0 0 0 0 0 1 0 0 1 1 0 ];

for jj = 1:M*L
    % add additional delays to polyphase filter
    bFirPoly{1,jj} =  ;
    % define and clear FIR delay chain
    firDelays{1,jj} = zeros(size(bFirPoly{1,jj}));
end

%% polyphase filtering
% declarations
adcCount =  ; % ADC counter
dacCount =  ; % DAC counter

sDataOut = zeros(M,L); % latest output values of all polyphase branches
sumOut = zeros(L,1);
y_m = [];

% ADC part
n = 0; m = 0;
while n <= length(x_n)-M
    for adcCount = % in which order to fill polyphase filter?
        n = n + 1;
        % new value from ADC
        sDataIn = x_n(n);
        switch adcCount
            case 0
                % L times: move new value to delay chain and do FIR filtering by dot product
                firDelays{6+1}  = [sDataIn firDelays{6+1}(1:end-1)];  sDataOut(1,1) = bFirPoly{6+1} *firDelays{6+1}';
                % add other polyphase filters here, but in ehich order

                % calculate sum of polyphase outputs, but where exactly?
                for kk = 1:L
                    sumOut(kk) = 0;
                    for jj = 1:M
                        sumOut(kk) = sumOut(kk) + sDataOut(jj,kk);
                    end
                end

            case 1
            % add other polyphase filters here

            case 2
            % add other polyphase filters here

            case M-1
            % add other polyphase filters here

        end

    end

    % DAC part
    for dacCount =     % in which order to read sums?
        m = m + 1;
        y_m(m) = L * sumOut(dacCount+1);
    end
end

figure(3);
% Create a cell array with a set of 12 RGB rainbow colors from red to violet
% - not a political statement but helps identify swapped polyphases
rainbowColors = {[1, 0, 0], [1, 0.5, 0], [1, 1, 0], [0.5, 1, 0], [0, 1, 0], [0, 1, 0.5], ...
    [0, 1, 1], [0, 0, 1], [0.5, 0, 1], [1, 0, 1], [1, 0, 0.5], [0.5, 0, 0.5]};

stem((0:length(x_n)-1)./(fS1), x_n); hold on;
for jj = 0:M*L-1
    stem((jj+M*L*(0:length(y_m(jj+1:M*L:end))-1))./fS2,y_m(jj+1:M*L:end), 'Color', rainbowColors{jj+1});
end
title('input $x[n/f_{S1}]$ output $y[m/f_{S2}]$ conventional filter, at rates $f_{S1}$, $f_{S2}$', 'Interpreter', 'latex');
xlabel('time in ms', 'Interpreter', 'latex');
ylabel('amplitude $x[n/f_{S1}]$, $y[m/f_{S2}]$', 'Interpreter', 'latex');
axis([0 0.02 -10000 10000])


