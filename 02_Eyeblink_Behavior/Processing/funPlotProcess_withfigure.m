function funPlotProcess_onlyThisFolder()

    clear
    clc
    close all

    % -------- CHOOSE ONE TRIAL FOLDER (e.g., A1) --------
    fprintf('Select the trial folder (e.g., 10_7_2024_01-A1)\n');
    videoDirectory = uigetdir('', 'Select Trial Folder');

    if videoDirectory == 0
        disp('No folder selected. Exiting.');
        return;
    end

    % Extract folder names
    [parentFolder, trialFolder] = fileparts(videoDirectory);

    % -------- FIND PROJECT ROOT --------
    % parentFolder = .../Video/10_7_2024_01
    % project = one level above "Video"
    projDirectory = fileparts(fileparts(parentFolder));

    % -------- DATA DIRECTORY --------
    dataDirectory = fullfile(projDirectory, 'Data');
    if ~exist(dataDirectory, 'dir')
        mkdir(dataDirectory);
    end

    % MAT filename for THIS A1 folder ONLY
    matFile = fullfile(dataDirectory, ['V_' trialFolder '.mat']);

    % -------- RUN VIDEO → DATA CONVERSION IF NEEDED --------
    if ~exist(matFile, 'file')
        funVideotransfertoData(videoDirectory, dataDirectory);
    end

    % -------- LOAD EYEBLINK DATA --------
    load(matFile, 'EyeblinkData');

    % -------- PLOT ALL TRIALS IN THIS FOLDER --------
    figure; hold on;
    title(['Eyeblink Traces for ', trialFolder], 'Interpreter', 'none');

    for i = 1:length(EyeblinkData)
        plot(EyeblinkData{i}, 'Color', [0.7 0.7 0.7]);   % light gray
    end

    % -------- COMPUTE AVERAGE TRACE --------
    minLength = min(cellfun(@length, EyeblinkData));
    truncated = cellfun(@(x) x(1:minLength), EyeblinkData, 'UniformOutput', false);
    mat = cell2mat(truncated');

    avgTrace = mean(mat, 1);

    plot(avgTrace, 'r', 'LineWidth', 2);  % highlight average

    xlabel('Frame Number');
    ylabel('Fraction Eyelid Closure (FEC)');
    legend({'Individual Trials', 'Average'}, 'Location', 'best');
    hold off;

    fprintf("Plotted %d trials from folder %s\n", length(EyeblinkData), trialFolder);
end
