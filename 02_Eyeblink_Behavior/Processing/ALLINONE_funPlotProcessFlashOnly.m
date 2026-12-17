function ALLINONE_funPlotProcessFlashOnly()
% ===============================================================
% FULLY INTEGRATED EYEBLINK FLASH-ONLY PIPELINE
%
% User selects the *Video* folder under Eyeblink_Program.
% Script automatically:
%   - Locates Eyeblink_Program parent folder
%   - Uses /Data for output
%   - Processes each animal folder
%   - Finds A12 baseline
%   - Processes E1/E2/E3 flash days ONLY
%   - Normalizes each flash trace using A12 baseline
%
% Author: ChatGPT (Final Stable Version)
% ===============================================================

clc; clear;
fprintf("\n==== Flash-Only Batch Processing (Integrated Version) ====\n\n");

%% ------------------------------------------------------------
% USER SELECTS /Video FOLDER
%% ------------------------------------------------------------
videoRoot = uigetdir([], 'Select the Video folder under Eyeblink_Program');

if videoRoot == 0
    error('No folder selected. Program stopped.');
end

projDirectory = fileparts(videoRoot);
dataDirectory = fullfile(projDirectory, 'Data');

if ~exist(dataDirectory, 'dir')
    mkdir(dataDirectory);
end

fprintf("Video folder selected: %s\n", videoRoot);
fprintf("Data will be saved to: %s\n\n", dataDirectory);


%% ------------------------------------------------------------
% FIND ANIMAL FOLDERS
%% ------------------------------------------------------------
animalFolders = dir(videoRoot);
animalFolders = animalFolders([animalFolders.isdir]);       % directories only
animalFolders = animalFolders(~ismember({animalFolders.name},{'.','..'}));  % remove . and ..

animalNames = {animalFolders.name};

fprintf("Found %d animals.\n", length(animalNames));


%% ------------------------------------------------------------
% PROCESS EACH ANIMAL
%% ------------------------------------------------------------
for ai = 1:length(animalNames)

    animalName = animalNames{ai};
    animalPath = fullfile(videoRoot, animalName);

    fprintf("\n=== Processing Animal: %s ===\n", animalName);


    %% --------------------------------------------------------
    % FIND A12 BASELINE FOLDER
    %% --------------------------------------------------------
    baselineFolder = [
    dir(fullfile(animalPath, '*-A12')) ;  % dash version
    dir(fullfile(animalPath, '*_A12'))   % underscore version
];

baselineFolder = baselineFolder([baselineFolder.isdir]);   % ensure only folders


    if isempty(baselineFolder)
        warning("No A12 baseline found for %s. Skipping.", animalName);
        continue;
    end

    vBaseDirectory = fullfile(animalPath, baselineFolder(1).name);
    fprintf("Baseline folder: %s\n", vBaseDirectory);


%% --------------------------------------------------------
% FIND FLASH FOLDERS: E1–E10 (supports -E# and _E#)
%% --------------------------------------------------------
flashFolders = [];

% Generate patterns for E1–E10
for e = 1:10
    dashPattern = sprintf('*-E%d', e);
    underPattern = sprintf('*_E%d', e);

    flashFolders = [
        flashFolders;
        dir(fullfile(animalPath, dashPattern));
        dir(fullfile(animalPath, underPattern))
    ];
end

% Keep only directories
flashFolders = flashFolders([flashFolders.isdir]);

if isempty(flashFolders)
    warning("No flash E1–E10 folders found for %s. Skipping.", animalName);
else
    fprintf("Found %d flash folders.\n", length(flashFolders));
end


    %% --------------------------------------------------------
    % PROCESS E1/E2/E3
    %% --------------------------------------------------------
    for fi = 1:length(flashFolders)

        flashName = flashFolders(fi).name;
        vVideoDirectory = fullfile(animalPath, flashName);

        fprintf("\nProcessing Flash Folder: %s\n", flashName);

        try
            funVideotransfertoDataFlashOnly(vBaseDirectory, vVideoDirectory, dataDirectory);
        catch ME
            warning("Error processing %s:\n%s", flashName, ME.message);
        end
    end
end

fprintf("\n==== Flash-only batch processing COMPLETE ====\n\n");

end  % END OF MAIN FUNCTION



%% **********************************************************************
%  PROCESS BASELINE + FLASH
%% **********************************************************************
function funVideotransfertoDataFlashOnly(vBaseDirectory, vVideoDirectory, vDataDirectory)

%% -------- Load A12 Baseline Videos ------------------------------------
BaseFiles = dir(fullfile(vBaseDirectory, '*.avi'));
if isempty(BaseFiles)
    error("No baseline .avi files found in %s", vBaseDirectory);
end

BaseNames = {BaseFiles.name};
BaseIdx = naturalSortNumeric(BaseNames);
BaseFiles = BaseFiles(BaseIdx);
BaseNames = BaseNames(BaseIdx);

fprintf("A12 baseline videos found: %d\n", length(BaseNames));


%% ---- Exclude every 10th file: 10,20,...110 -----------------------------
excludeIdx = 10:10:length(BaseNames);
includeIdx = setdiff(1:length(BaseNames), excludeIdx);

fprintf("Baseline used trials: %s\n", mat2str(includeIdx));


%% ---- Read baseline traces ---------------------------------------------
baselineTraces = {};
for i = includeIdx
    vid = VideoReader(fullfile(vBaseDirectory, BaseNames{i}));
    trace = funVideoProcess(vid);
    baselineTraces{end+1} = trace;
end


%% ---- Equalize lengths for averaging -----------------------------------
minLen = min(cellfun(@length, baselineTraces));
baseMat = zeros(length(baselineTraces), minLen);

for i = 1:length(baselineTraces)
    baseMat(i,:) = baselineTraces{i}(1:minLen);   % FIXED BUG
end

baselineAvg = mean(baseMat, 1);
nummax = max(baselineAvg);
nummin = min(baselineAvg);

fprintf("Baseline range: min=%.3f  max=%.3f\n", nummin, nummax);


%% -------- Process Flash Videos -----------------------------------------
FlashFiles = dir(fullfile(vVideoDirectory, '*.avi'));

FlashNames = {FlashFiles.name};
FlashIdx = naturalSortNumeric(FlashNames);

FlashFiles = FlashFiles(FlashIdx);
FlashNames = FlashNames(FlashIdx);

EyeblinkData = cell(1, length(FlashNames));

fprintf("Flash videos found: %d\n", length(FlashNames));

for k = 1:length(FlashNames)
    vid = VideoReader(fullfile(vVideoDirectory, FlashNames{k}));
    rawTrace = funVideoProcess(vid);

    EyeblinkData{k} = funStandardization(rawTrace, nummax, nummin);
end


%% -------- Save Output ---------------------------------------------------
[~, folderShortName] = fileparts(vVideoDirectory);
outfile = fullfile(vDataDirectory, ['V_' folderShortName '.mat']);
save(outfile, 'EyeblinkData');

fprintf("Saved: %s\n", outfile);

end



%% **********************************************************************
%  Eyeblink Extraction From Video
%% **********************************************************************
function Eyeblink = funVideoProcess(videoObj)

numFrames = videoObj.NumFrames;
Eyeblink = zeros(1, numFrames);

SE = strel('disk', 5);

for i = 1:numFrames
    frame = read(videoObj, i);

    if size(frame,3) > 1
        frame = rgb2gray(frame);
    end

    bw = frame > 180;
    bw = imdilate(bw, SE);

    Eyeblink(i) = (1 - nnz(bw == 0) / numel(bw)) * 100;
end

end



%% **********************************************************************
%  Normalize Traces
%% **********************************************************************
function out = funStandardization(trace, maxVal, minVal)
    out = 100 * (trace - minVal) / (maxVal - minVal);
end



%% **********************************************************************
%  Natural Sorting Function
%% **********************************************************************
function idx = naturalSortNumeric(nameList)

nums = zeros(1, length(nameList));

for k = 1:length(nameList)
    token = regexp(nameList{k}, '\d+', 'match');
    if isempty(token)
        nums(k) = inf;
    else
        nums(k) = str2double(token{end});
    end
end

[~, idx] = sort(nums);

end
