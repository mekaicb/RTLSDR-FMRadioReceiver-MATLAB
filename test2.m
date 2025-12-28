
if isempty(sdrinfo('0'));
  error('Device Not Connected'); 
end

rx = comm.SDRRTLReceiver(... % setting up rtl-sdr as a receiver
       'CenterFrequency', 100.1e6, ... % arbuitrary center freq
       'SampleRate', 2.4e6, ... % +-1.2MHz bandwidth from center frequency
       'SamplesPerFrame', 65536, ... % chosen to optimize cpu usage + audio clarity
       'OutputDataType', 'double'); % outputs I/Q Info

fs = rx.SampleRate; % Get the sample rate from the receiver object  

deviceWriter = audioDeviceWriter('SampleRate', 48000);

specRaw = spectrumAnalyzer(...
   'SampleRate', fs, ...
   'PlotAsTwoSidedSpectrum', true, ...
   'FrequencySpan', 'Full', ...
   'Title', 'Live Spectrum: Raw sigData', ...
   'YLimits', [-100, -20]);

specTuned = spectrumAnalyzer( ...
   'SampleRate', fs, ...
   'PlotAsTwoSidedSpectrum', true, ...
   'FrequencySpan', 'Full', ...
   'Title', 'Live Spectrum: Tuned Signal', ...
   'YLimits', [-100, -20]);

fmDemod = comm.FMDemodulator(... 
   'SampleRate', 200e3, ...
   'FrequencyDeviation', 75e3);

lpf = designfilt( ...
   'lowpassfir', ...
   'PassbandFrequency', 75e3, ...
   'StopbandFrequency', 100e3, ...
   'PassbandRipple', 1, ...
   'StopbandAttenuation', 60, ...
   'SampleRate', 200e3);

   % Setting target frequency
   ftarget = 99.9e6; % ADJUST THIS TO CHANGE CHANNEL
   freqShift = rx.CenterFrequency - ftarget; %1Mhz

   % fps = 2.4M Samples/sec / 32768 samples/frame = 71fps

   % t = # samples / samples per sec
   t = (0:65535)'/fs;
   t = double(t);

   phase_acc = 0; % used to save phase between frames

   fprintf("Playing Audio...Ctrl+C to Stop");

   try
       while true
           [sigData, len] = rx(); % sigData has properties defined by object rx, len is the # samples actually collected in the frame
           sigData = double(sigData) * 0.5; % prevent audio clipping
    
           % specRaw(sigData); % testing to look for nearby peaks
           
           % tuning to desired freq
           tunedData = sigData .* exp(1j*(2*pi*freqShift*t + phase_acc));
           tunedSig = resample(tunedData, 200e3, fs);
           tunedSig = filter(lpf, tunedSig);
    
           specTuned(tunedData); % testing to ensure shifted to peak
    
           phase_acc = double(mod(phase_acc + 2*pi*freqShift*len/fs, 2*pi));
    
           % fm demodulation
           audioRaw = fmDemod(tunedSig); % Perform FM demodulation on the tuned signal
          
           % resampling for human hearing
           audioClear = resample(audioRaw, 48e3, 200e3);
    
           deviceWriter(audioClear);
       end

   catch ME % "try-catch ME" used to prevent code from ignoring release(rx) when ctrl+c is pressed by user
       if strcmp(ME.identifier, 'MATLAB:interrupt')
            fprintf('\nRadio stopped by user.\n');
       end
   end

release(rx);
release(deviceWriter);