function funLearningAbility_v04_Adopted()

    clear; clc;

    %% ============================================================
    % USER SELECTS THE TOP VIDEO FOLDER (e.g. .../Eyeblink_Program/Video)
    %% ============================================================
    disp("Select the TOP Video folder (e.g. /Eyeblink_Program/Video)");
    videoRoot = uigetdir('', 'Select TOP Video Folder');
    if videoRoot == 0
        disp("No folder selected. Exiting...");
        return;
    end

    %% Project/Data folder automatically derived
    projDirectory = fileparts(videoRoot);   % Eyeblink_Program
    dataDirectory = fullfile(projDirectory, 'Data');

    if ~exist(dataDirectory,'dir')
        error("Data folder does NOT exist. Run batch processing first.");
    end

    %% ============================================================
    % FIND ALL ANIMAL FOLDERS UNDER /Video
    %% ============================================================
    animalDirs = dir(videoRoot);
    animalDirs = animalDirs([animalDirs.isdir]);
    animalNames = {animalDirs.name};
    animalNames = animalNames(~startsWith(animalNames,'.'));  % remove .DS_Store, etc.

    if isempty(animalNames)
        error("No animal folders found inside %s", videoRoot);
    end

    %% ============================================================
    % LOOP THROUGH ALL ANIMALS
    %% ============================================================
    for ai = 1:length(animalNames)

        animalName = animalNames{ai};
        fprintf("\n=================================\n");
        fprintf("Processing ANIMAL: %s\n", animalName);
        fprintf("=================================\n");

        %% ========================================================
        % UPDATED V-file detection: supports dash AND underscore
        %% ========================================================
        vfiles_dash  = dir(fullfile(dataDirectory, ['V_' animalName '-*.mat']));
        vfiles_under = dir(fullfile(dataDirectory, ['V_' animalName '_*.mat']));
        vfiles = [vfiles_dash; vfiles_under];

        if isempty(vfiles)
            warning("No V files found for %s — skipping\n", animalName);
            continue;
        end

        %% Extract trial tags and natural-sort them
        rawTags = erase({vfiles.name}, {'.mat','V_'});
        [sortedTags, order] = naturalSortTrialNames(rawTags);
        vfiles = vfiles(order);

        %% Prepare Excel file
        excelFile = fullfile(dataDirectory, sprintf('%s_Learning.xlsx', animalName));
        if exist(excelFile,'file'), delete(excelFile); end

        SummaryTable = table();
        TrialTable   = table();
        FlashOnly    = table();

        Fs = 250;    % sampling rate (Hz)

        %% ========================================================
        % PROCESS EACH TRIAL FILE
        %% ========================================================
        for fi = 1:length(vfiles)

            trialTag = sortedTags{fi};
            fprintf("   - %s\n", trialTag);

            load(fullfile(vfiles(fi).folder,vfiles(fi).name), "EyeblinkData");
            N = numel(EyeblinkData);

            CR       = false(N,1);
            Amp      = zeros(N,1);
            Lat      = nan(N,1);
            blockAmp = [];
            blockNums = [];

            for t = 1:N
                trace = EyeblinkData{t};
                baseline = mean(trace(1:round(Fs*0.10)));

                flashStart = round(Fs*0.10);
                flashEnd   = round(Fs*0.42);

                %% -----------------------------------------------
                % Amplitude = peak amplitude above baseline
                %% -----------------------------------------------
                Amp(t) = max(trace(flashStart:flashEnd)) - baseline;

                %% -----------------------------------------------
                % CR Detection: Amp > 10
                %% -----------------------------------------------
                if Amp(t) > 10
                    CR(t) = true;

                    %% -----------------------------------------------
                    % **CR ONSET LATENCY** (FIRST RISING DEVIATION)
                    %% -----------------------------------------------
                    seg = trace(flashStart:flashEnd) - baseline;

                    idxOnset = NaN;

                    for j = 2:length(seg)-1
                        if seg(j) > 5 && ...                   % above noise
                           (trace(flashStart+j-1) - trace(flashStart+j-2)) > 0.5 && ... % slope rising
                           seg(j+1) > seg(j)                  % continue rising
                            idxOnset = j;
                            break;
                        end
                    end

                    if ~isnan(idxOnset)
                        Lat(t) = (flashStart + idxOnset - 1)/Fs * 1000; % ms
                    end

                end

                %% Flash-only block amplitude (10, 20, ..., 110)
                if mod(t,10)==0
                    blockNums(end+1) = t;
                    blockAmp(end+1)  = Amp(t);
                end
            end

            %% =====================================================
            % SUMMARY METRICS FOR THIS DAY
            %% =====================================================
            CRpct  = sum(CR)/N * 100;
            AvgAmp = mean(Amp);

            %% =====================================================
            % AVERAGE-TRACE LATENCY (first rising)
            %% =====================================================
            minLen = min(cellfun(@length, EyeblinkData));
            tracesMat = zeros(N, minLen);
            for tt = 1:N
                tracesMat(tt,:) = EyeblinkData{tt}(1:minLen);
            end

            avgTrace = mean(tracesMat,1);
            baseline_avg = mean(avgTrace(1:round(Fs*0.10)));
            segAvg = avgTrace(flashStart:flashEnd) - baseline_avg;

            avgLatency = NaN;
            for j = 2:length(segAvg)-1
                if segAvg(j) > 5 && ...
                   (segAvg(j) - segAvg(j-1)) > 0.5 && ...
                    segAvg(j+1) > segAvg(j)
                    avgLatency = (flashStart + j - 1)/Fs * 1000;
                    break;
                end
            end

            %% Add to Summary
            SummaryTable = [
                SummaryTable;
                table({trialTag}, CRpct, AvgAmp, avgLatency, ...
                    'VariableNames', {'TrialTag','CRpercent','AvgAmplitude','AvgTraceLatency'})
            ];

            %% Add to Trials sheet
            TrialTable = [
                TrialTable;
                table(repmat({trialTag},N,1), (1:N)', CR, Amp, Lat, ...
                    'VariableNames',{'TrialTag','TrialNum','HasCR','Amplitude','Latency'})
            ];

            %% Add flash-only blocks to sheet 3
            FlashOnly = [
                FlashOnly;
                table(repmat({trialTag},length(blockAmp),1), blockNums', blockAmp', ...
                    'VariableNames', {'TrialTag','TrialNum','FlashOnlyAmp'})
            ];
        end

        %% WRITE EXCEL
        writetable(SummaryTable, excelFile, 'Sheet','Summary');
        writetable(TrialTable,   excelFile, 'Sheet','Trials');
        writetable(FlashOnly,    excelFile, 'Sheet','FlashOnly');

        fprintf("Saved Excel → %s\n", excelFile);
    end

    fprintf("\n===== ALL ANIMALS COMPLETED =====\n");
end


%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
% Natural sorting A1,A2,...A12,E1,E2,E3,RA1,RA2 etc
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
function [sorted, order] = naturalSortTrialNames(tags)

    expr = '^(.*)[-_]([A-Za-z]+)(\d+)$';
    prefix = strings(numel(tags),1);
    num    = zeros(numel(tags),1);

    for i = 1:numel(tags)
        tok = regexp(tags{i}, expr, 'tokens');
        if isempty(tok)
            prefix(i) = "Z";
            num(i) = 9999;
        else
            prefix(i) = tok{1}{2};
            num(i) = str2double(tok{1}{3});
        end
    end

    T = table(prefix, num);
    [~, order] = sortrows(T, {'prefix','num'});
    sorted = tags(order);
end
