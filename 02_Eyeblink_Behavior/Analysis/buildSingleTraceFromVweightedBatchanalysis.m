function batchBuildSingleTraceFromV()

    %% ============================================
    % Select folder containing V files
    %% ============================================
    vDir = uigetdir('', 'Select folder containing V_*.mat files');
    if vDir == 0
        disp('No folder selected. Exiting...');
        return;
    end

    vFiles = dir(fullfile(vDir,'V_*.mat'));
    if isempty(vFiles)
        error('No V_*.mat files found in selected folder');
    end

    fprintf('Found %d V files\n', numel(vFiles));

    %% ============================================
    % Summary table across files
    %% ============================================
    Summary = table();

    %% ============================================
    % Loop through V files
    %% ============================================
    for i = 1:numel(vFiles)

        file = vFiles(i).name;
        path = vFiles(i).folder;

        fprintf('\nProcessing %s (%d/%d)\n', ...
            file, i, numel(vFiles));

        %% ---- Run SAME logic as single-file version ----
        load(fullfile(path,file),'EyeblinkData');

        Fs = 250;
        flashStart = round(Fs*0.10);
        flashEnd   = round(Fs*0.42);
        baseIdx    = 1:flashStart;

        N = numel(EyeblinkData);

        minLen = min(cellfun(@length,EyeblinkData));
        traces = zeros(N,minLen);

        for t = 1:N
            trace = EyeblinkData{t}(1:minLen);
            trace = trace - mean(trace(baseIdx));
            traces(t,:) = trace;
        end

        Amp = zeros(N,1);
        for t = 1:N
            Amp(t) = max(traces(t,flashStart:flashEnd));
        end

        weights = Amp;
        weights(weights < 0) = 0;

        if sum(weights) == 0
            singleTrace = mean(traces,1);
        else
            singleTrace = (weights' * traces) / sum(weights);
        end

        avgTrace = mean(traces,1);

        seg = singleTrace(flashStart:flashEnd);
        singleLatency = NaN;
        for j = 2:length(seg)-1
            if seg(j) > 5 && ...
               (seg(j) - seg(j-1)) > 0.5 && ...
                seg(j+1) > seg(j)
                singleLatency = (flashStart + j - 1)/Fs * 1000;
                break;
            end
        end

        timeMs = (0:minLen-1)/Fs * 1000;

        %% ============================================
        % Save per-file Excel
        %% ============================================
        TraceTable = table( ...
            timeMs(:), ...
            avgTrace(:), ...
            singleTrace(:), ...
            'VariableNames', {'Time_ms','AvgTrace','SingleTrace'} );

        excelFile = fullfile(path, ...
            strrep(file,'.mat','_trace.xlsx'));

        writetable(TraceTable, excelFile);

        %% ============================================
        % Append to summary
        %% ============================================
        Summary = [Summary; table( ...
            {file}, N, mean(Amp), singleLatency, ...
            'VariableNames', ...
            {'Vfile','NumTrials','MeanAmplitude','Latency_ms'})];
    end

    %% ============================================
    % Save summary Excel
    %% ============================================
    summaryFile = fullfile(vDir,'Batch_Trace_Summary.xlsx');
    writetable(Summary, summaryFile);

    fprintf('\nBatch analysis completed.\n');
    fprintf('Summary saved to: %s\n', summaryFile);

end
