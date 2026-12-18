%% === Batch POSITIVE Complex Spike Detection + TTL-aligned Analysis for all .txt files in folder ===
% Assumptions about each .txt:
%   Col 1 = time (ms)
%   Col 2 = TTL (V)
%   Col 3..end = ephys signals
% Detects POSITIVE-going complex spikes (CS) with a refractory to avoid double counting.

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
outputDir = fullfile(inputDir, 'CS_Positive_AnalysisResults');
if ~exist(outputDir, 'dir')
    mkdir(outputDir);
end

%% --- Sampling rate (ONCE) ---
Fs = input('Enter the sampling rate (Hz): ');
dt = 1 / Fs; %#ok<NASGU>

%% --- Filter choice (ONCE) ---
disp('Filter Options:');
disp('1 - Low-pass filter');
disp('2 - High-pass filter');
disp('3 - Band-pass filter');
disp('Recommended for CS (if Fs allows): band-pass 30–3000 Hz');
filterChoice = input('Choose a filter type (1, 2, or 3): ');

switch filterChoice
    case 1
        low_cutoff = input('Enter the low-pass cutoff frequency (Hz): ');
        if low_cutoff >= Fs/2, error('Low cutoff must be < Nyquist (Fs/2).'); end
        [b, a] = butter(4, low_cutoff / (Fs/2), 'low');
        filterLabel = sprintf('Low-pass (%g Hz)', low_cutoff);

    case 2
        high_cutoff = input('Enter the high-pass cutoff frequency (Hz): ');
        if high_cutoff >= Fs/2, error('High cutoff must be < Nyquist (Fs/2).'); end
        [b, a] = butter(4, high_cutoff / (Fs/2), 'high');
        filterLabel = sprintf('High-pass (%g Hz)', high_cutoff);

    case 3
        disp('Band-pass recommendations: SS=300–3000 Hz, CS/SS+CS=30–3000 Hz');
        low_cutoff  = input('Enter the band-pass LOW cutoff (Hz): ');
        high_cutoff = input('Enter the band-pass HIGH cutoff (Hz): ');
        if high_cutoff >= Fs/2
            error('High cutoff must be < Nyquist (Fs/2). Your Fs=%g Hz so max cutoff is < %g Hz.', Fs, Fs/2);
        end
        if low_cutoff <= 0 || low_cutoff >= high_cutoff
            error('Band-pass must satisfy 0 < low_cutoff < high_cutoff.');
        end
        [b, a] = butter(4, [low_cutoff high_cutoff] / (Fs/2), 'bandpass');
        filterLabel = sprintf('Band-pass (%g-%g Hz)', low_cutoff, high_cutoff);

    otherwise
        error('Invalid filter choice.');
end

%% --- Optional notch filter (ONCE) ---
use_notch = input('Apply 60 Hz notch filter? (1=yes, 0=no): ');
if use_notch == 1
    notchFilt = designfilt('bandstopiir', 'FilterOrder', 2, ...
        'HalfPowerFrequency1', 59, 'HalfPowerFrequency2', 61, ...
        'DesignMethod', 'butter', 'SampleRate', Fs);
end

%% --- Thresholding method (ONCE) ---
disp('Thresholding Options:');
disp('1 - Multiplier of standard deviation (recommended 3–5×)');
disp('2 - Absolute value threshold');
thresh_choice = input('Choose thresholding method (1 or 2): ');

if thresh_choice == 1
    multiplier = input('Enter multiplier for STD (e.g., 3 to 5): ');
elseif thresh_choice == 2
    abs_thresh = input('Enter absolute minimum POSITIVE peak height: ');
else
    error('Invalid thresholding choice.');
end

%% --- CS detection mode (ONCE) ---
disp('Complex Spike Detection Options:');
disp('1 - Simple: threshold + refractory only (fast, good baseline)');
disp('2 - Automatic: threshold + refractory + spikelet/shape check (stricter)');
cs_mode = input('Choose CS detection mode (1 or 2): ');

%% --- Refractory to prevent double counting (ONCE) ---
cs_refrac_ms = input('Enter CS refractory (ms) to prevent double counting (recommend 8–15): ');
minDist = round((cs_refrac_ms/1000) * Fs);

%% --- Waveform window around each candidate (for saving / shape check) ---
pre_ms  = 5;
post_ms = 15;
pre_samp  = round(Fs * pre_ms/1000);
post_samp = round(Fs * post_ms/1000);

%% --- TTL-aligned settings (ONCE) ---
do_ttl = input('Run TTL-aligned analysis for signal column 3? (1=yes, 0=no): ');
if do_ttl == 1
    pre_window  = input('Enter pre-stimulus window (seconds, e.g., 0.5): ');
    post_window = input('Enter post-stimulus window (seconds, e.g., 1.0): ');
    bin_size    = input('Enter PSTH bin size (seconds, e.g., 0.05): ');
end

%% ===== Process each file =====
for f = 1:numel(files)

    file_path = fullfile(inputDir, files(f).name);
    [~, baseFile, ~] = fileparts(file_path);
    fprintf('\n=== Processing file %d/%d: %s ===\n', f, numel(files), files(f).name);

    %% --- Load TXT file ---
    opts = detectImportOptions(file_path, 'Delimiter', '\t');
    opts.VariableNamesLine = 1;
    opts.DataLines = 2;
    df = readmatrix(file_path, opts);

    if isempty(df) || size(df,2) < 3
        fprintf('⚠️ Skipping %s (needs >=3 columns: time, TTL, signal...)\n', baseFile);
        continue;
    end

    time = df(:,1) / 1000; % Convert time from ms to s
    TTL  = df(:,2); % The TTL signal is stored in the second column

    % Store CS spike times per signal column (index = col-1)
    all_cs_times = cell(1, size(df,2)-1);

    %% --- Calculate stimulus onsets (based on TTL) ---
    TTL_bin = TTL > 5; % Identify TTL rising edges (stimulus onset)
    TTL_diff = diff([0; TTL_bin]); % Find where the TTL rises (stimulus onset)
    stim_onsets_idx = find(TTL_diff == 1); % Get the index of each stimulus onset
    stim_onsets_time = time(stim_onsets_idx); % Convert indices to times

    %% --- Analyze each signal column (3..end) ---
    for col = 3:size(df,2)

        signal = df(:,col);

        % Filter (zero-phase)
        filtered_signal = filtfilt(b, a, signal);
        if use_notch == 1
            filtered_signal = filtfilt(notchFilt, filtered_signal);
        end

        % Threshold (positive peaks)
        if thresh_choice == 1
            min_height = std(filtered_signal) * multiplier;
            fprintf('Col %d: min POS peak height %.4f (%.1fx STD)\n', col-1, min_height, multiplier);
        else
            min_height = abs_thresh;
            fprintf('Col %d: absolute min POS peak height %.4f\n', col-1, min_height);
        end

        % Candidate POSITIVE peaks + refractory (prevents double counting)
        [cand_peaks, cand_idx] = findpeaks(filtered_signal, ...
            'MinPeakHeight', min_height, ...
            'MinPeakDistance', minDist);

        % Optional: shape/spikelet check for CS
        cs_idx = [];
        cs_times = [];
        cs_waveforms = [];

        for k = 1:numel(cand_idx)
            idx = cand_idx(k);
            if idx - pre_samp < 1 || idx + post_samp > numel(filtered_signal)
                continue;
            end

            wf = filtered_signal(idx-pre_samp : idx+post_samp);

            if cs_mode == 1
                % Accept candidate as CS
                cs_idx(end+1,1) = idx; %#ok<SAGROW>
                cs_times(end+1,1) = time(idx); %#ok<SAGROW>
                cs_waveforms(end+1,:) = wf; %#ok<SAGROW>

            else
                % Mode 2: require “spikelets” after the main peak
                post_wf = wf(pre_samp+1:end); % Post portion of waveform

                % Peak prominence threshold relative to waveform scale
                prom = 0.10 * max(abs(wf));
                [~, locs] = findpeaks(post_wf, 'MinPeakProminence', prom);

                % Require at least N post-peak “spikelets”
                min_spikelets = 2; % tune: 1–3
                if numel(locs) >= min_spikelets
                    cs_idx(end+1,1) = idx; %#ok<SAGROW>
                    cs_times(end+1,1) = time(idx); %#ok<SAGROW>
                    cs_waveforms(end+1,:) = wf; %#ok<SAGROW>
                end
            end
        end

        % Final de-dup safety (keep one event per refractory window)
        if ~isempty(cs_times)
            keep = [true; diff(cs_times) > (cs_refrac_ms/1000)];
            cs_times = cs_times(keep);
            cs_idx   = cs_idx(keep);
            if ~isempty(cs_waveforms)
                cs_waveforms = cs_waveforms(keep,:);
            end
        end

        all_cs_times{col-1} = cs_times;

        %% --- Save individual trial data to an Excel file ---
        time_bin_edges = -pre_window:bin_size:post_window;  % Define time bins based on the pre-window and post-window
        time_s = (stim_onsets_time - stim_onsets_time(1));  % Adjust time to stimulus onset
        
        % Initialize the matrix for storing spike counts in each trial and time bin
        trial_data_matrix = zeros(length(time_bin_edges)-1, numel(stim_onsets_time)); % Pre-allocate matrix
        
        % Loop over each trial and count the spikes within each time bin
        for tr = 1:numel(stim_onsets_time)
            t0 = stim_onsets_time(tr); % Stimulus onset time
            trial_spikes = cs_times - t0; % Calculate the relative spike times for this trial
            trial_spikes = trial_spikes(trial_spikes >= -pre_window & trial_spikes <= post_window);
            trial_data_matrix(:, tr) = histcounts(trial_spikes, time_bin_edges); % Count spikes in each time bin
        end
        
        % Convert the trial data matrix to a table for saving to Excel
        trial_data_table = array2table(trial_data_matrix, 'VariableNames', strcat('Trial_', string(1:numel(stim_onsets_time))));
        
        % Define the filename for saving the individual trial data
        trial_data_filename = fullfile(outputDir, sprintf('%s_col_%d_%s_individual_trial_data.xlsx', baseFile, col-1, strrep(filterLabel, ' ', '_')));
        
        % Write the trial data table to an Excel file
        writetable(trial_data_table, trial_data_filename);
        fprintf('Trial data saved to %s\n', trial_data_filename);

        %% --- Save CS analysis (POSCS_analysis.xlsx) ---
        % Create the spike_table with the detected complex spike times (cs_times)
        spike_table = table(cs_times, 'VariableNames', {'Time_s'});

        % Create the ISI_table (Inter-Spike Intervals)
        ISI = diff(cs_times);  % Calculate the ISI (time between consecutive spikes)
        ISI_table = table((1:numel(ISI))', ISI, 'VariableNames', {'Interval_Index','ISI_s'});

        % Save the spike times and ISI data to an Excel file
        excel_filename = fullfile(outputDir, sprintf('%s_col_%d_%s_POSCS_analysis.xlsx', baseFile, col-1, strrep(filterLabel,' ','_')));
        writetable(spike_table, excel_filename, 'Sheet', 'CS_Times');
        writetable(ISI_table, excel_filename, 'Sheet', 'CS_ISI');

        %% --- Save CS waveforms (optional) ---
        if ~isempty(cs_waveforms)
            wf_table = array2table(cs_waveforms);
            wf_file = fullfile(outputDir, sprintf('%s_col_%d_POSCS_Waveforms.xlsx', baseFile, col-1));
            writetable(wf_table, wf_file);
        end

        %% --- Generate and Save the Additional Plot (split_col_2_Band-pass_(30-3000_Hz)_POSCS.png) ---
        fig2 = figure('Visible','on'); 
        
        % Precompute TTL edges once
        TTL_bin_plot  = TTL > 5;
        TTL_diff_plot = diff([0; TTL_bin_plot]);
        ttl_up_idx    = find(TTL_diff_plot == 1);
        ttl_dn_idx    = find(TTL_diff_plot == -1);

        % ================= PANEL 1 =================
        subplot(3,1,1);
        plot(time, signal);
        hold on;

        if ~isempty(ttl_up_idx)
            xline(time(ttl_up_idx), '--g', 'LineWidth', 1);
        end
        if ~isempty(ttl_dn_idx)
            xline(time(ttl_dn_idx), '--m', 'LineWidth', 1);
        end

        title(sprintf('%s | Raw (Col %d)', baseFile, col-1));
        xlabel('Time (s)'); ylabel('Voltage');

        % ================= PANEL 2 =================
        subplot(3,1,2);
        plot(time, filtered_signal);
        hold on;

        if ~isempty(ttl_up_idx)
            xline(time(ttl_up_idx), '--g', 'LineWidth', 1);
        end
        if ~isempty(ttl_dn_idx)
            xline(time(ttl_dn_idx), '--m', 'LineWidth', 1);
        end

        title(sprintf('Filtered - %s', filterLabel));
        xlabel('Time (s)'); ylabel('Voltage');

        % ================= PANEL 3 =================
        subplot(3,1,3);
        plot(time, filtered_signal); 
        hold on;

        if ~isempty(cs_idx)
            plot(time(cs_idx), filtered_signal(cs_idx), 'bo');
        end

        if ~isempty(ttl_up_idx)
            xline(time(ttl_up_idx), '--g', 'LineWidth', 1);
        end
        if ~isempty(ttl_dn_idx)
            xline(time(ttl_dn_idx), '--m', 'LineWidth', 1);
        end

        title(sprintf('POSITIVE CS detections (refrac=%g ms)', cs_refrac_ms));
        xlabel('Time (s)'); ylabel('Voltage');
        
        set(fig2,'Renderer','painters')

        % Save the figure with a new name
        saveas(fig2, fullfile(outputDir, sprintf('%s_col_%d_%s_POSCS.png', baseFile, col-1, strrep(filterLabel, ' ', '_'))));
        print(fig2, fullfile(outputDir, sprintf('%s_col_%d_%s_POSCS.pdf', baseFile, col-1, strrep(filterLabel, ' ', '_'))), '-dpdf', '-painters');
        
        % Optionally, you can rename the saved figure for this specific case:
        saveas(fig2, fullfile(outputDir, '38V1150401_split_col_2_Band-pass_(30-3000_Hz)_POSCS.png'));
        print(fig2, fullfile(outputDir, '38V1150401_split_col_2_Band-pass_(30-3000_Hz)_POSCS.pdf'), '-dpdf', '-painters');
        
        fprintf('Figure saved as 38V1150401_split_col_2_Band-pass_(30-3000_Hz)_POSCS.png\n');
    end

    %% --- Analyze each signal column (3..end) ---
    for col = 3:size(df,2)

        signal = df(:,col);

        % Filter (zero-phase)
        filtered_signal = filtfilt(b, a, signal);
        if use_notch == 1
            filtered_signal = filtfilt(notchFilt, filtered_signal);
        end

        % Threshold (positive peaks)
        if thresh_choice == 1
            min_height = std(filtered_signal) * multiplier;
            fprintf('Col %d: min POS peak height %.4f (%.1fx STD)\n', col-1, min_height, multiplier);
        else
            min_height = abs_thresh;
            fprintf('Col %d: absolute min POS peak height %.4f\n', col-1, min_height);
        end

        % Candidate POSITIVE peaks + refractory (prevents double counting)
        [cand_peaks, cand_idx] = findpeaks(filtered_signal, ...
            'MinPeakHeight', min_height, ...
            'MinPeakDistance', minDist);

        % Optional: shape/spikelet check for CS
        cs_idx = [];
        cs_times = [];
        cs_waveforms = [];

        for k = 1:numel(cand_idx)
            idx = cand_idx(k);
            if idx - pre_samp < 1 || idx + post_samp > numel(filtered_signal)
                continue;
            end

            wf = filtered_signal(idx-pre_samp : idx+post_samp);

            if cs_mode == 1
                % Accept candidate as CS
                cs_idx(end+1,1) = idx; %#ok<SAGROW>
                cs_times(end+1,1) = time(idx); %#ok<SAGROW>
                cs_waveforms(end+1,:) = wf; %#ok<SAGROW>

            else
                % Mode 2: require “spikelets” after the main peak
                post_wf = wf(pre_samp+1:end); % Post portion of waveform

                % Peak prominence threshold relative to waveform scale
                prom = 0.10 * max(abs(wf));
                [~, locs] = findpeaks(post_wf, 'MinPeakProminence', prom);

                % Require at least N post-peak “spikelets”
                min_spikelets = 2; % tune: 1–3
                if numel(locs) >= min_spikelets
                    cs_idx(end+1,1) = idx; %#ok<SAGROW>
                    cs_times(end+1,1) = time(idx); %#ok<SAGROW>
                    cs_waveforms(end+1,:) = wf; %#ok<SAGROW>
                end
            end
        end

        % Final de-dup safety (keep one event per refractory window)
        if ~isempty(cs_times)
            keep = [true; diff(cs_times) > (cs_refrac_ms/1000)];
            cs_times = cs_times(keep);
            cs_idx   = cs_idx(keep);
            if ~isempty(cs_waveforms)
                cs_waveforms = cs_waveforms(keep,:);
            end
        end

        all_cs_times{col-1} = cs_times;

        %% --- Generate and Save Raster + PSTH Figures ---
        % Assuming that cs_times contains the detected complex spike times
        % and stim_onsets_time contains the stimulus onset times

        % Define the figure for both plots
        fig2 = figure('Visible','on'); 

        % Raster Plot (POS CS aligned to TTL)
        subplot(2,1,1); hold on;
        for tr = 1:numel(stim_onsets_time)
            t0 = stim_onsets_time(tr);  % Stimulus onset time
            rel = cs_times - t0;        % Calculate relative spike times for this trial
            rel = rel(rel >= -pre_window & rel <= post_window); % Keep only relevant spikes
            for s = 1:numel(rel)
                line([rel(s) rel(s)], [tr-0.4 tr+0.4], 'Color', 'k'); % Plot as vertical lines
            end
        end
        title('Raster (POS CS aligned to TTL)');
        xlabel('Time from Stim (s)');
        ylabel('Trial');
        xlim([-pre_window post_window]);
        xline(0,'--r','LineWidth',1.5); % Add stimulus onset line

        % PSTH (POS CS)
        subplot(2,1,2);
        bin_edges = -pre_window:bin_size:post_window;  % Define time bins based on pre and post windows
        bin_centers = bin_edges(1:end-1) + bin_size / 2; % Bin center for PSTH plot

        aligned = [];  % Collect all spike times aligned to stimulus
        for tr = 1:numel(stim_onsets_time)
            t0 = stim_onsets_time(tr);  % Stimulus onset time
            rel = cs_times - t0;        % Calculate relative spike times for this trial
            rel = rel(rel >= -pre_window & rel <= post_window); % Keep only relevant spikes
            aligned = [aligned; rel(:)]; %#ok<SAGROW> % Append to aligned spikes
        end

        % Compute PSTH counts and firing rate (Hz)
        psth_counts = histcounts(aligned, bin_edges); 
        psth_rate = psth_counts / (bin_size * numel(stim_onsets_time)); % Firing rate in Hz

        % Plot PSTH
        yyaxis left;
        bar(bin_centers, psth_counts, 1, 'FaceAlpha', 0.5, 'EdgeColor', 'none');
        ylabel('Count');

        yyaxis right;
        plot(bin_centers, psth_rate, 'r-', 'LineWidth', 2);
        ylabel('Rate (Hz)');
        xlabel('Time from Stim (s)');
        title('PSTH (POS CS)');
        xlim([-pre_window post_window]);
        xline(0, '--r', 'LineWidth', 1.5); % Add stimulus onset line

        set(fig2,'Renderer','painters')

        % Save the figure with a new name
        saveas(fig2, fullfile(outputDir, sprintf('%s_TTL_POSCS_PSTH_Raster.png', baseFile)));
        print(fig2, fullfile(outputDir, sprintf('%s_TTL_POSCS_PSTH_Raster.pdf', baseFile)), '-dpdf', '-painters');

        fprintf('Figure saved as %s_TTL_POSCS_PSTH_Raster.png\n', baseFile);

        %% --- Save PSTH data to Excel ---
        % Create a table to store PSTH data: Bin Centers, Count, and Firing Rate
        psth_table = table(bin_centers', psth_counts', psth_rate', ...
            'VariableNames', {'Time_s','Spike_Count','Firing_Rate_Hz'});

        % Define the filename for saving the PSTH data
        psth_filename = fullfile(outputDir, sprintf('%s_TTL_POSCS_PSTH_data.xlsx', baseFile));

        % Write the table to an Excel file
        writetable(psth_table, psth_filename);
        fprintf('PSTH data saved to %s\n', psth_filename);

    end

end

%% --- Final completion message ---
fprintf('\n✅ Finished! Outputs saved in:\n%s\n', outputDir);