%% === Batch NEGATIVE Simple Spike (SS) Detection + TTL-aligned Analysis ===
% Assumptions about each .txt:
  % Col 1 = time (ms)
%   Col 2 = TTL (V)
%   Col 3..end = ephys signals
% Detects NEGATIVE-going simple spikes (SS)

close all; clear; clc;

%% --- Select folder ---
inputDir = uigetdir(pwd, 'Select folder containing .txt files to analyze');
if inputDir == 0
    error('No folder selected.');
end

%% ---------- FIND .TXT FILES (RECURSIVE FALLBACK) ----------
% Search for all .txt files in the selected folder and subfolders
files = dir(fullfile(inputDir, '**', '*.txt'));  % Recursive search in subdirectories

% Filter out hidden files starting with ._ (macOS metadata files)
files = files(~startsWith({files.name}, '._'));

if isempty(files)
    error('❌ No .txt files found in the selected folder or any subfolders.');
end

fprintf('Found %d .txt files to process.\n', numel(files));

%% --- Output folder ---
outputDir = fullfile(inputDir, 'SS_Negative_AnalysisResults');
if ~exist(outputDir, 'dir')
    mkdir(outputDir);
end

%% --- Sampling rate (ONCE) ---
Fs = input('Enter the sampling rate (Hz): ');
dt = 1 / Fs; %#ok<NASGU>

%% --- Filter choice (ONCE) ---
disp('Filter Options:');
disp('1 - High-pass filter');
disp('2 - Band-pass filter');
disp('Recommended for SS: band-pass 300–3000 Hz');
filterChoice = input('Choose a filter type (1 or 2): ');

switch filterChoice
    case 1
        high_cutoff = input('Enter the high-pass cutoff frequency (Hz): ');
        [b, a] = butter(4, high_cutoff / (Fs/2), 'high');
        filterLabel = sprintf('High-pass (%g Hz)', high_cutoff);

    case 2
        low_cutoff  = input('Enter band-pass LOW cutoff (Hz): ');
        high_cutoff = input('Enter band-pass HIGH cutoff (Hz): ');
        [b, a] = butter(4, [low_cutoff high_cutoff] / (Fs/2), 'bandpass');
        filterLabel = sprintf('Band-pass (%g-%g Hz)', low_cutoff, high_cutoff);

    otherwise
        error('Invalid filter choice.');
end

%% --- Optional notch filter ---
use_notch = input('Apply 60 Hz notch filter? (1=yes, 0=no): ');
if use_notch == 1
    notchFilt = designfilt('bandstopiir','FilterOrder',2, ...
        'HalfPowerFrequency1',59,'HalfPowerFrequency2',61, ...
        'SampleRate',Fs);
end

%% --- Thresholding method ---
disp('Thresholding Options:');
disp('1 - Multiplier of STD (recommended 4–5×)');
disp('2 - Absolute threshold');
thresh_choice = input('Choose thresholding method (1 or 2): ');

if thresh_choice == 1
    multiplier = input('Enter STD multiplier (e.g., 4 or 5): ');
else
    abs_thresh = input('Enter absolute NEGATIVE threshold (positive number): ');
end

%% --- SS refractory ---
ss_refrac_ms = input('Enter SS refractory (ms, recommend 1–2): ');
minDist = round((ss_refrac_ms/1000) * Fs);

%% --- Waveform window ---
pre_ms  = 2;
post_ms = 3;
pre_samp  = round(Fs * pre_ms/1000);
post_samp = round(Fs * post_ms/1000);

%% --- TTL-aligned settings ---
do_ttl = input('Run TTL-aligned analysis for signal column 3? (1=yes, 0=no): ');
if do_ttl
    pre_window  = input('Pre-stimulus window (s): ');
    post_window = input('Post-stimulus window (s): ');
    bin_size    = input('PSTH bin size (s): ');
end

%% ===== Process each file =====
for f = 1:numel(files)
    
    % Skip files that start with "._" (macOS hidden metadata files)
    if startsWith(files(f).name, '._')
        fprintf('⚠️ Skipping hidden file: %s\n', files(f).name);
        continue; % Skip to the next file
    end

    file_path = fullfile(inputDir, files(f).name);
    [~, baseFile, ~] = fileparts(file_path);
    fprintf('\nProcessing file %d/%d: %s\n', f, numel(files), files(f).name);


    %% --- Load data ---
    df = readmatrix(file_path);
    time = df(:,1) / 1000; % ms → s
    TTL  = df(:,2);

    all_ss_times = cell(1, size(df,2)-2);

    %% --- Loop channels ---
    for col = 3:size(df,2)

        signal = df(:,col);

        % Filter (zero-phase)
        filtered_signal = filtfilt(b, a, signal);
        if use_notch
            filtered_signal = filtfilt(notchFilt, filtered_signal);
        end

        inv_sig = -filtered_signal;  % Negative-going spikes are detected

        if thresh_choice == 1
            min_height = std(inv_sig) * multiplier;  % Threshold for detecting spikes
        else
            min_height = abs_thresh;
        end

        [~, cand_idx] = findpeaks(inv_sig, ...
            'MinPeakHeight', min_height, ...
            'MinPeakDistance', minDist);

        ss_idx = [];
        ss_times = [];
        ss_waveforms = [];

        for k = 1:numel(cand_idx)
            idx = cand_idx(k);
            if idx-pre_samp < 1 || idx+post_samp > numel(filtered_signal)
                continue;
            end
            ss_idx(end+1,1) = idx; %#ok<SAGROW>
            ss_times(end+1,1) = time(idx); %#ok<SAGROW>
            ss_waveforms(end+1,:) = filtered_signal(idx-pre_samp:idx+post_samp); %#ok<SAGROW>
        end

        % Final de-duplication based on refractory period
        if ~isempty(ss_times)
            keep = [true; diff(ss_times) > ss_refrac_ms/1000];
            ss_times = ss_times(keep);
            ss_idx   = ss_idx(keep);
            ss_waveforms = ss_waveforms(keep,:);
        end

        all_ss_times{col-2} = ss_times;

        %% --- Save SS data (like CS) ---
        
        % Save Band-pass Filter Analysis (like CS Band-pass analysis)
        filter_analysis_path = fullfile(outputDir, sprintf('%s_col_%d_Band-pass_(%g-%g_Hz)_SS_analysis.xlsx', baseFile, col-2, low_cutoff, high_cutoff));
        writetable(table({filterLabel}), filter_analysis_path);
        
        % Save SS times
        ss_times_path = fullfile(outputDir, sprintf('%s_col_%d_SS_Times.xlsx', baseFile, col-2));
        writetable(table(ss_times, 'VariableNames', {'Time_s'}), ss_times_path);

        % Save ISI data
        isi = diff(ss_times);  % Compute ISI
        ss_isi_path = fullfile(outputDir, sprintf('%s_col_%d_SS_ISI.xlsx', baseFile, col-2));
        writetable(table(isi, 'VariableNames', {'ISI_s'}), ss_isi_path);

        % Save SS waveforms
        if ~isempty(ss_waveforms)
            waveforms_path = fullfile(outputDir, sprintf('%s_col_%d_SS_Waveforms.xlsx', baseFile, col-2));
            writetable(array2table(ss_waveforms), waveforms_path);
        end
        
        %% --- Save Long-form raster data ---
        raster_data_path = fullfile(outputDir, sprintf('%s_col_%d_SS_raster_longform.xlsx', baseFile, col-2));
        raster_table = table(ss_idx, ss_times, 'VariableNames', {'Spike_Index', 'Spike_Time_s'});
        writetable(raster_table, raster_data_path);

        %% --- Plot ---
        fig = figure('Visible','on');
        subplot(2,1,1);
        plot(time, filtered_signal);
        hold on;
        plot(time(ss_idx), filtered_signal(ss_idx), 'r.');

        % ===== PATCH: add TTL up/down markers on top graph =====
        TTL_bin_plot  = TTL > 5;                 % same TTL threshold as TTL-aligned section
        TTL_diff_plot = diff([0; TTL_bin_plot]); % pad to keep indexing aligned
        ttl_up_idx    = find(TTL_diff_plot == 1);
        ttl_dn_idx    = find(TTL_diff_plot == -1);

        if ~isempty(ttl_up_idx)
            xline(time(ttl_up_idx), '--g', 'LineWidth', 1.0);
        end
        if ~isempty(ttl_dn_idx)
            xline(time(ttl_dn_idx), '--m', 'LineWidth', 1.0);
        end
        % ===== END PATCH =====

        set(fig,'Renderer','painters')
        zoom on
        pan on

        title(sprintf('%s | NEG SS detections (Col %d)', baseFile, col-2));
        xlabel('Time (s)'); ylabel('Voltage');

        subplot(2,1,2);
        isi = diff(ss_times);
        histogram(isi, 50);
        xlabel('ISI (s)'); ylabel('Count');
        title('ISI distribution');

        ss_plot_path = fullfile(outputDir, sprintf('%s_col_%d_NEGSS.png', baseFile, col-2));
        saveas(fig, ss_plot_path);

        ss_plot_pdf = fullfile(outputDir, sprintf('%s_col_%d_NEGSS.pdf', baseFile, col-2));
        print(fig, ss_plot_pdf, '-dpdf', '-painters');

    end

    % --- TTL-aligned analysis for SS (Signal Column 3) ---
    if do_ttl == 1
        ss_times_col3 = all_ss_times{1};  % <-- if your SS times are from col=3 only

        % Check if ss_times_col3 is empty
        if isempty(ss_times_col3)
            fprintf('TTL-aligned: no NEG SS detected for %s (Column 3).\n', baseFile);
            continue; % Skip to the next file or iteration
        end

        TTL_bin = TTL > 5;
        TTL_diff = diff([0; TTL_bin]);
        stim_onsets_idx = find(TTL_diff == 1);
        stim_onsets_time = time(stim_onsets_idx);

        if isempty(ss_times_col3)
            fprintf('TTL-aligned: no NEG SS detected for %s.\n', baseFile);
        elseif isempty(stim_onsets_time)
            fprintf('TTL-aligned: no TTL rising edges detected in %s.\n', baseFile);
        else
            fig = figure('Visible','on');
            subplot(2,1,1); hold on;

            individual_trial_data = cell(numel(stim_onsets_time), 1); % Store individual trial data
            aligned = [];  % Initialize aligned to store all relative spike times for histogram
            time_bin_edges = -pre_window:bin_size:post_window;  % Define time bins

            % Loop through each trial
            for tr = 1:numel(stim_onsets_time)
                t0 = stim_onsets_time(tr);
                rel = ss_times_col3 - t0; % Get time relative to the stimulus onset
                rel = rel(rel >= -pre_window & rel <= post_window);

                % Save individual trial data (relative times)
                individual_trial_data{tr} = rel;  % Store the trial-specific spike times

                % Append the relative spike times to 'aligned'
                aligned = [aligned; rel(:)];  %#ok<SAGROW> % Concatenate all trial spikes for histcounts

                for s = 1:numel(rel)
                    line([rel(s) rel(s)], [tr-0.4 tr+0.4], 'Color', 'k');
                end
            end
            title('Raster (NEG SS aligned to TTL)');
            xlabel('Time from Stim (s)'); ylabel('Trial');
            xlim([-pre_window post_window]);
            xline(0,'--r','LineWidth',1.5);

            % --- Save individual trial data to an Excel file ---
            % Create time bins and count spikes in each bin for each trial
            time_s = (stim_onsets_time - stim_onsets_time(1)); %#ok<NASGU> % Adjust time to stimulus onset

            trial_data_matrix = zeros(length(time_bin_edges)-1, numel(individual_trial_data)); % Pre-allocate matrix
            for tr = 1:numel(individual_trial_data)
                trial_spikes = individual_trial_data{tr};
                trial_data_matrix(:, tr) = histcounts(trial_spikes, time_bin_edges); % Count spikes in each time bin
            end
            
            % Create the table with 'Time_s' and each trial as a column
            trial_data_table = array2table([time_bin_edges(1:end-1)', trial_data_matrix], ...
                'VariableNames', ['Time_s', arrayfun(@(x) sprintf('Trial_%d', x), 1:numel(individual_trial_data), 'UniformOutput', false)]);

            % Save to Excel file
            individual_data_filename = fullfile(outputDir, sprintf('%s_TTL_SS_Trial_Data.xlsx', baseFile));
            writetable(trial_data_table, individual_data_filename);

            bin_edges   = -pre_window:bin_size:post_window;
            bin_centers = bin_edges(1:end-1) + bin_size/2;

            psth_counts = histcounts(aligned, bin_edges);  % Count spikes in each bin
            psth_rate   = psth_counts / (bin_size * numel(stim_onsets_time)); % Convert count to rate (Hz)

            subplot(2,1,2);
            yyaxis left
            bar(bin_centers, psth_counts, 1, ...
                'FaceColor', [0.4 0.7 0.9], ...
                'EdgeColor', 'none');
            ylabel('Count');
            ylim([0 max(psth_counts)*1.2])
            
            yyaxis right
            plot(bin_centers, psth_rate, 'r-', 'LineWidth', 2);
            ylabel('Rate (Hz)');
            
            xlabel('Time from Stim (s)');
            title('PSTH (NEG SS)');
            xlim([-pre_window post_window]);
            xline(0,'--r','LineWidth',1.5);
            set(gca,'Box','off');

            % Save TTL-aligned PSTH data
            psth_data_path = fullfile(outputDir, sprintf('%s_TTL_SS_PSTH_data.xlsx', baseFile));
            psth_table = table(bin_centers', psth_counts', psth_rate', ...
                'VariableNames', {'Time_s','Spike_Count','Firing_Rate_Hz'});
            writetable(psth_table, psth_data_path);

            % Save the TTL-aligned raster plot
            ttl_raster_path = fullfile(outputDir, sprintf('%s_TTL_SS_PSTH_Raster.png', baseFile));
            saveas(fig, ttl_raster_path);

            ttl_raster_pdf = fullfile(outputDir, sprintf('%s_TTL_SS_PSTH_Raster.pdf', baseFile));
            print(fig, ttl_raster_pdf, '-dpdf', '-painters');
        end
    end

end

fprintf('\n✅ NEGATIVE SS analysis complete.\n');