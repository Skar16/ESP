% L-to-M sample rate converter design  --  group ESPL/02:  L=4, M=3, fS1=33.33 kHz
% based on SRC_L_to_M_template.m (LTL, 21/23 Nov 2025), completed
%
% Polyphase schedule (derived: branch i = mod(b*M - a*L, M*L), extra delay z^-1 if b*M < a*L)
% a = ADC counter 0..M-1 (input phase), b = DAC counter 0..L-1 (output phase)
%   a=0: b=0->H12,0, b=1->H12,3, b=2->H12,6, b=3->H12,9
%   a=1: b=0->H12,8(+1), b=1->H12,11(+1), b=2->H12,2, b=3->H12,5
%   a=2: b=0->H12,4(+1), b=1->H12,7(+1), b=2->H12,10(+1), b=3->H12,1

clear all;
close all;
clc;

% decimation and interpolation factors
M= 3; L= 4;

% input sampling frequency
fS1 = 100e3/3;

% output sampling frequency
fS2 = fS1*L/M;

% input test signal
x_n = 10000 * cos(2*pi*100/fS1*(0:0.02*fS1));

% upsample
x_n_upsampled = zeros(1, length(x_n) * L);
x_n_upsampled(1:L:end) = x_n;

%% determination of conventional filter H(z)

% filter magnitude response edges (filter runs at fS1*L)
% stopband edge = (fS1*L)/(2*max(L,M)) = min(fS1,fS2)/2 : removes images (interpolation) and alias band (decimation)
fStop = fS1*L/(2*max(L,M));
fPass = 0.97*fStop;

dStop = 10^(-40/20);   % 40 dB minimum stopband attenuation (linear)
dPass = 0.01;          % passband ripple (linear)

% filter order
[nFirPM,fo,mo,w] = firpmord( [fPass fStop], [1 0], [dPass dStop], fS1*L);
fprintf('\n N_FIR=%d by Parks-McClellan\n', nFirPM);

% number of coefficients (= nFirConv+1) must be a multiple of M*L
nFirConv = ceil((nFirPM+1)/(M*L))*(M*L) - 1;
fprintf('\n N_FIR=%d as multiple of M*L (%d coefficients)\n\n', nFirConv, nFirConv+1);

% Parks-McClellan filter design
bFirConv = firpm(nFirConv ,fo,mo,w);

% bFirConv = (0:1:35); % test vector

freqAxisNorm=(0:4095)/8192;

H_z = freqz(bFirConv,1,2*pi*freqAxisNorm);

figure(1);
plot(freqAxisNorm*fS1*L,db(H_z)),grid
ylim([-55 5])
xline(fPass,'--'); xline(fStop,'--');

title(sprintf('Magnitude response of FIR filter for L=%d, M=%d in dB',L,M), 'Interpreter', 'latex');
xlabel('Frequency $f$ in Hz, Nyquist range', 'Interpreter', 'latex');
ylabel('$|H(e^{j\Omega})|$ in dB', 'Interpreter', 'latex');

% phase response (linear phase, group delay nFirConv/2 samples at fS1*L)
figure(4);
plot(freqAxisNorm*fS1*L,unwrap(angle(H_z))),grid
title(sprintf('Phase response of FIR filter for L=%d, M=%d',L,M), 'Interpreter', 'latex');
xlabel('Frequency $f$ in Hz, Nyquist range', 'Interpreter', 'latex');
ylabel('$\angle H(e^{j\Omega})$ in rad', 'Interpreter', 'latex');

figure(2);
y_conv = L * filter(bFirConv, 1, x_n_upsampled);
plot((0:length(x_n)-1)./(fS1),x_n); hold on;
plot((0:length(y_conv(1:M:end))-1)./(fS1*L/M),y_conv(1:M:end));

title('input $x[n]$ output $y[n]$ conventional filter, at rates $f_{S1}$, $f_{S2}$', 'Interpreter', 'latex');
xlabel('time in s', 'Interpreter', 'latex');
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
addDlyInBranch = [0 0 0 0 1 0 0 1 1 0 1 1 ];

for jj = 1:M*L
    % add additional delays to polyphase filter (one delay z^-1 = one leading zero coefficient)
    bFirPoly{1,jj} = [zeros(1,addDlyInBranch(jj)) bFirPoly{1,jj}];
    % define and clear FIR delay chain
    firDelays{1,jj} = zeros(size(bFirPoly{1,jj}));
end

%% export of coefficients as 1Q15 C header (replaces write_coeff() if it is not at hand)
%% export of coefficients as 1Q15 C header using write_coeff()

fid = fopen(sprintf('coeff_L%d_M%d.h',L,M),'w');
if fid == -1
    error('Could not open coefficient file for writing.');
end

fprintf(fid,'// polyphase coefficients H_{M*L,i}(z), 1Q15, incl. leading zero for extra delay\n');
fprintf(fid,'#define SRC_L %d\n#define SRC_M %d\n\n',L,M);

for jj = 1:M*L
    N_del = length(bFirPoly{1,jj});               % branch length incl. extra delay zero
    fprintf(fid,'#define LEN_H%d %d\n', jj-1, N_del);
    write_coeff(fid, sprintf('bFirPoly%d', jj-1), bFirPoly{1,jj}, N_del);
end

fclose(fid);
%fid = fopen(sprintf('coeff_L%d_M%d.h',L,M),'w');
%fprintf(fid,'// polyphase coefficients H_{M*L,i}(z), 1Q15, incl. leading zero for extra delay\n');
%fprintf(fid,'#define SRC_L %d\n#define SRC_M %d\n\n',L,M);
%for jj = 1:M*L
%    cQ = min(max(round(bFirPoly{1,jj}*2^15),-2^15),2^15-1);
%%    fprintf(fid,'#define LEN_H%d %d\n', jj-1, length(cQ));
%    fprintf(fid,'const short bFirPoly%d[%d] = {', jj-1, length(cQ));
%    fprintf(fid,'%d, ', cQ(1:end-1)); fprintf(fid,'%d};\n\n', cQ(end));
%end
%fclose(fid);

%% polyphase filtering
% declarations
adcCount = 0; % ADC counter
dacCount = 0; % DAC counter

sDataOut = zeros(M,L); % latest output values of all polyphase branches
sumOut = zeros(L,1);
y_m = [];

% ADC part
n = 0; m = 0;
while n <= length(x_n)-M
    for adcCount = 0:M-1 % input samples are distributed in time order a = 0,1,...,M-1
        n = n + 1;
        % new value from ADC
        sDataIn = x_n(n);
        switch adcCount
            case 0
                % input phase a=0: x[3q+0] is fed to L=4 polyphase filters (b = 0..3)
                % H12,0  ->  output phase b=0
                firDelays{0+1} = [sDataIn firDelays{0+1}(1:end-1)];  sDataOut(0+1,0+1) = bFirPoly{0+1} * firDelays{0+1}';
                % H12,3  ->  output phase b=1
                firDelays{3+1} = [sDataIn firDelays{3+1}(1:end-1)];  sDataOut(0+1,1+1) = bFirPoly{3+1} * firDelays{3+1}';
                % H12,6  ->  output phase b=2
                firDelays{6+1} = [sDataIn firDelays{6+1}(1:end-1)];  sDataOut(0+1,2+1) = bFirPoly{6+1} * firDelays{6+1}';
                % H12,9  ->  output phase b=3
                firDelays{9+1} = [sDataIn firDelays{9+1}(1:end-1)];  sDataOut(0+1,3+1) = bFirPoly{9+1} * firDelays{9+1}';

            case 1
                % input phase a=1: x[3q+1] is fed to L=4 polyphase filters (b = 0..3)
                % H12,8 (+z^-1)  ->  output phase b=0
                firDelays{8+1} = [sDataIn firDelays{8+1}(1:end-1)];  sDataOut(1+1,0+1) = bFirPoly{8+1} * firDelays{8+1}';
                % H12,11 (+z^-1)  ->  output phase b=1
                firDelays{11+1} = [sDataIn firDelays{11+1}(1:end-1)];  sDataOut(1+1,1+1) = bFirPoly{11+1} * firDelays{11+1}';
                % H12,2  ->  output phase b=2
                firDelays{2+1} = [sDataIn firDelays{2+1}(1:end-1)];  sDataOut(1+1,2+1) = bFirPoly{2+1} * firDelays{2+1}';
                % H12,5  ->  output phase b=3
                firDelays{5+1} = [sDataIn firDelays{5+1}(1:end-1)];  sDataOut(1+1,3+1) = bFirPoly{5+1} * firDelays{5+1}';

            case 2
                % input phase a=2: x[3q+2] is fed to L=4 polyphase filters (b = 0..3)
                % H12,4 (+z^-1)  ->  output phase b=0
                firDelays{4+1} = [sDataIn firDelays{4+1}(1:end-1)];  sDataOut(2+1,0+1) = bFirPoly{4+1} * firDelays{4+1}';
                % H12,7 (+z^-1)  ->  output phase b=1
                firDelays{7+1} = [sDataIn firDelays{7+1}(1:end-1)];  sDataOut(2+1,1+1) = bFirPoly{7+1} * firDelays{7+1}';
                % H12,10 (+z^-1)  ->  output phase b=2
                firDelays{10+1} = [sDataIn firDelays{10+1}(1:end-1)];  sDataOut(2+1,2+1) = bFirPoly{10+1} * firDelays{10+1}';
                % H12,1  ->  output phase b=3
                firDelays{1+1} = [sDataIn firDelays{1+1}(1:end-1)];  sDataOut(2+1,3+1) = bFirPoly{1+1} * firDelays{1+1}';

                % all M inputs of this block are processed -> sum the M polyphase outputs
                % belonging to each of the L output phases (once per block, in the last ADC case)
                for kk = 1:L
                    sumOut(kk) = 0;
                    for jj = 1:M
                        sumOut(kk) = sumOut(kk) + sDataOut(jj,kk);
                    end
                end

        end

    end

    % DAC part
    for dacCount = 0:L-1    % sums are read out in order b = 0,1,...,L-1
        m = m + 1;
        y_m(m) = L * sumOut(dacCount+1);
    end
end

% check against conventional implementation (should be ~1e-10 or smaller)
y_ref = y_conv(1:M:end);
fprintf('max. deviation polyphase vs. conventional: %g\n', max(abs(y_m - y_ref(1:length(y_m)))));

figure(3);
% Create a cell array with a set of 12 RGB rainbow colors from red to violet
% - not a political statement but helps identify swapped polyphases
rainbowColors = {[1, 0, 0], [1, 0.5, 0], [1, 1, 0], [0.5, 1, 0], [0, 1, 0], [0, 1, 0.5], ...
    [0, 1, 1], [0, 0, 1], [0.5, 0, 1], [1, 0, 1], [1, 0, 0.5], [0.5, 0, 0.5]};

stem((0:length(x_n)-1)./(fS1), x_n); hold on;
for jj = 0:M*L-1
    stem((jj+M*L*(0:length(y_m(jj+1:M*L:end))-1))./fS2,y_m(jj+1:M*L:end), 'Color', rainbowColors{jj+1});
end
title('input $x[n/f_{S1}]$ output $y[m/f_{S2}]$ polyphase implementation, at rates $f_{S1}$, $f_{S2}$', 'Interpreter', 'latex');
xlabel('time in s', 'Interpreter', 'latex');
ylabel('amplitude $x[n/f_{S1}]$, $y[m/f_{S2}]$', 'Interpreter', 'latex');
axis([0 0.02 -10000 10000])
