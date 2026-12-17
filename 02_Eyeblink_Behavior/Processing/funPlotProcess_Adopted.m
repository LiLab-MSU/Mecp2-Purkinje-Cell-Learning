function funPlotProcess_Adopted(videoDirectory, projDirectory)
% If no inputs → ask user to pick a trial manually
% If inputs provided → batch mode

    % -------- NO-ARGUMENT MODE (manual use) --------
    if nargin == 0
        fprintf('Select a TRIAL folder (e.g., 10_7_2024_01-A1)\n');
        videoDirectory = uigetdir('', 'Select Trial Folder');
        if videoDirectory == 0
            disp('No folder selected. Exiting.');
            return;
        end
        projDirectory = fullfile('/Users/yileweng/Desktop', 'Ca Slice analysis', 'Eyeblink_Program');
    end

    % -------- FIXED DATA DIRECTORY --------
    dataDirectory = fullfile(projDirectory, 'Data');
    if ~exist(dataDirectory, 'dir')
        mkdir(dataDirectory);
    end

    % Extract folder name
    [~, trialFolder] = fileparts(videoDirectory);
    matFile = fullfile(dataDirectory, ['V_' trialFolder '.mat']);

    % Generate .mat if missing
    if ~exist(matFile, 'file')
        funVideotransfertoData(videoDirectory, dataDirectory);
    end

    load(matFile, 'EyeblinkData');

    % -------- PLOT INDIVIDUAL TRACES --------
    figure; hold on;
    title(['Eyeblink For ', trialFolder], 'Interpreter', 'none');

    for i = 1:length(EyeblinkData)
        plot(EyeblinkData{i}, 'Color', [0.7 0.7 0.7]);
    end

    % -------- AVERAGE TRACE --------
    minLength = min(cellfun(@length, EyeblinkData));
    truncated = cellfun(@(x) x(1:minLength), EyeblinkData, 'UniformOutput', false);
    avgTrace = mean(cell2mat(truncated'), 1);

    plot(avgTrace, 'r', 'LineWidth', 2);

    % -------- LABELS --------
    Fs = 250;
    xticks(0 : 0.2*Fs : minLength);
    xticklabels({'0','0.2','0.4','0.6','0.8','1.0'});
    xlabel('Time from Tone (s)');
    ylabel('Fraction Eyelid Closure (FEC)');
    legend({'Individual Trials','Average FEC'}, 'Location', 'best');

    hold off;

end
