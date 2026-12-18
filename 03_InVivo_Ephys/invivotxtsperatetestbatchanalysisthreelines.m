%% === Batch Split of Malformed .txt Files into THREE Numeric Columns ===
% If no .txt files are found in the selected folder, this script will
% automatically search all subfolders and process any .txt files it finds.

clear; clc; close all;

%% ---------- SELECT FOLDER ----------
inputDir = uigetdir(pwd, 'Select folder containing raw malformed .txt files');
if inputDir == 0
    error('❌ No folder selected.');
end
fprintf('📂 Selected folder: %s\n', inputDir);

%% ---------- FIND .TXT FILES (RECURSIVE FALLBACK) ----------
files = dir(fullfile(inputDir, '*.txt'));

% Filter out hidden files starting with ._ (macOS metadata files)
files = files(~startsWith({files.name}, '._'));  % This filters the hidden files

if isempty(files)
    fprintf('⚠️ No .txt files in the selected folder. Searching subfolders...\n');
    files = dir(fullfile(inputDir, '**', '*.txt'));  % Recursive search
    
    % Filter out hidden files starting with ._ in subfolders
    files = files(~startsWith({files.name}, '._'));  % This filters hidden files in subfolders
end

if isempty(files)
    error('❌ No .txt files found in the selected folder OR any subfolders.');
end

fprintf('✅ Found %d .txt files to process.\n\n', length(files));


%% ---------- PROCESS EACH FILE ----------
for f_idx = 1:length(files)
    % Full path to current file (works for recursive results too)
    filePath = fullfile(files(f_idx).folder, files(f_idx).name);
    filename = files(f_idx).name;

    fprintf('=== Processing (%d/%d): %s ===\n', f_idx, length(files), filePath);

    % Create output directory next to the file (per-folder SplitResults)
    outputDir = fullfile(files(f_idx).folder, 'SplitResults');
    if ~exist(outputDir, 'dir')
        mkdir(outputDir);
    end

    % --- Read file lines ---
    fid = fopen(filePath, 'r');
    if fid == -1
        fprintf('⚠️ Could not open %s — skipping.\n', filePath);
        continue;
    end
    rawText = textscan(fid, '%s', 'Delimiter', '\n');
    fclose(fid);
    lines = rawText{1};

    % --- Initialize storage ---
    timeVals = [];
    col2Vals = [];
    col3Vals = [];

    % --- Parse each line ---
    for i = 1:length(lines)
        line = strtrim(lines{i});
        if isempty(line)
            continue;
        end

        % Match floating-point numbers with exactly 6 digits after decimal
        nums = regexp(line, '([-+]?\d+\.\d{6})', 'match');

        if numel(nums) >= 3
            timeVals(end+1,1) = str2double(nums{1}); %#ok<*SAGROW>
            col2Vals(end+1,1) = str2double(nums{2});
            col3Vals(end+1,1) = str2double(nums{3});
        else
            % only print occasional skips to avoid spam
            if mod(i,2000)==0
                fprintf('⚠️ Line %d skipped (not 3 numbers): %s\n', i, line);
            end
        end
    end

    % --- Save cleaned data ---
    if isempty(timeVals)
        fprintf('❌ No valid lines extracted from %s — skipping save.\n\n', filePath);
        continue;
    end

    cleanData = [timeVals, col2Vals, col3Vals];

    [~, baseName, ~] = fileparts(filename);
    outputFile = fullfile(outputDir, [baseName '_split.txt']);

    fid = fopen(outputFile, 'w');
    fprintf(fid, 'Time_ms\tTTL\tCurrent_mV\n');
    fprintf(fid, '%.6f\t%.6f\t%.6f\n', cleanData');
    fclose(fid);

    fprintf('✅ %d valid lines written to: %s\n\n', size(cleanData,1), outputFile);
end

fprintf('🎉 Batch splitting complete!\n');
