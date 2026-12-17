function funVideotransfertoData(videoDirectory, dataDirectory)
% Reads all AVI in this folder, extracts eyeblink traces, normalizes them

    videoFiles = dir(fullfile(videoDirectory, '*.avi'));

    if isempty(videoFiles)
        warning('No AVI files found in %s', videoDirectory);
        return;
    end

    % Sort file names
    names = {videoFiles.name};
    VideoName = funFileSort(names);

    EyeblinkData = cell(1, length(videoFiles));

    % -------- Extract raw eyeblink traces --------
    for k = 1:length(videoFiles)
        videoPath = fullfile(videoFiles(k).folder, VideoName{k});
        vObj = VideoReader(videoPath);
        EyeblinkData{k} = funVideoProcess(vObj);
    end

    % -------- Baseline = all trials EXCEPT 10,20,30... --------
    allIdx = 1:length(EyeblinkData);
    excludeIdx = 10:10:length(EyeblinkData);
    baselineIdx = setdiff(allIdx, excludeIdx);

    minLen = min(cellfun(@length, EyeblinkData(baselineIdx)));
    baseMat = zeros(length(baselineIdx), minLen);

    for i = 1:length(baselineIdx)
        baseMat(i,:) = EyeblinkData{baselineIdx(i)}(1:minLen);
    end

    baseAvg = mean(baseMat, 1);

    nummax = max(baseAvg);
    nummin = min(baseAvg);

    % -------- Normalize ALL trials --------
    for k = 1:length(EyeblinkData)
        EyeblinkData{k} = funStandardization(EyeblinkData{k}, nummax, nummin);
    end

    % -------- Save --------
    [~, folderName] = fileparts(videoDirectory);
    save(fullfile(dataDirectory, ['V_' folderName '.mat']), 'EyeblinkData');

    fprintf('Saved: %s\n', fullfile(dataDirectory, ['V_' folderName '.mat']));
end
