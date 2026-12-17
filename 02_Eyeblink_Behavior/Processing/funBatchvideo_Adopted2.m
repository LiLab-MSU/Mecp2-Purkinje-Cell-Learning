function funBatchvideo_AnalyzeAll()

    clc; clear;

    % -------- USER SELECTS VIDEO FOLDER --------
    videoRoot = uigetdir([], 'Select the Video folder containing all animals');

    if videoRoot == 0
        disp("No Video folder selected. Exiting.");
        return;
    end

    fprintf("Selected Video folder:\n%s\n\n", videoRoot);

    % -------- Create /Data inside parent folder --------
    projDirectory = fileparts(videoRoot);
    dataDirectory = fullfile(projDirectory, 'Data');

    if ~exist(dataDirectory, 'dir')
        mkdir(dataDirectory);
    end

    % -------- FIND ALL ANIMAL FOLDERS --------
    animals = dir(videoRoot);
    animals = animals([animals.isdir]);
    animals = animals(~startsWith({animals.name}, '.'));

    fprintf("Found %d session folders.\n", length(animals));

    for ai = 1:length(animals)

        sessionName = animals(ai).name;
        sessionPath = fullfile(videoRoot, sessionName);

        fprintf("\n=== Processing Session: %s ===\n", sessionName);

        % -------- FIND TRIAL FOLDERS --------
        trials = dir(sessionPath);
        trials = trials([trials.isdir]);
        trials = trials(~startsWith({trials.name}, '.'));

        trialNames = {trials.name};

        % UNIVERSAL: accept A, E, AND RA folders
        validIndex = ...
            contains(trialNames, '_A')  | contains(trialNames, '-A')  | ...
            contains(trialNames, '_E')  | contains(trialNames, '-E')  | ...
            contains(trialNames, '_RA') | contains(trialNames, '-RA');

        trials = trials(validIndex);

        fprintf("Found %d valid trial folders.\n", sum(validIndex));

        if isempty(trials)
            disp("No A, E, or RA folders found in this session.");
            continue;
        end

        % -------- PROCESS EACH TRIAL FOLDER --------
        for ti = 1:length(trials)

            trialName = trials(ti).name;
            trialPath = fullfile(sessionPath, trialName);

            fprintf("   Processing %s ...\n", trialName);

            % output file path
            matFile = fullfile(dataDirectory, ['V_' trialName '.mat']);

            try
                if ~exist(matFile, 'file')
                    funVideotransfertoData(trialPath, dataDirectory);
                else
                    fprintf("   Already processed: %s\n", matFile);
                end
            catch ME
                warning("Error processing %s:\n%s\n", trialName, ME.message);
            end
        end
    end

    fprintf("\nBatch analysis complete.\n");
end
