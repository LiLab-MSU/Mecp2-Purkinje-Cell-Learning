% CHANGE FOLDER ON STARTUP IF NEEDED
% Define the base directory containing 'Below' and 'Above' folders
baseDirectory = 'F:\Pellet Reaching\Cohort 1';  % Adjust path as needed

% Automatically construct paths for 'Below' and 'Above' folders
belowBaseFolderPath = fullfile(baseDirectory, 'below');
aboveBaseFolderPath = fullfile(baseDirectory, 'above');

% Check if the 'Below' and 'Above' folders exist
if ~isfolder(belowBaseFolderPath) || ~isfolder(aboveBaseFolderPath)
    error('The specified base directory does not contain "below" and/or "above" folders.');
end

% Get the list of subfolders in the 'Below' folder
belowFolders = dir(belowBaseFolderPath);
belowFolders = belowFolders([belowFolders.isdir]);  % Keep only directories
belowFolders = belowFolders(~ismember({belowFolders.name}, {'.', '..'}));  % Exclude '.' and '..'

% Loop over each mouse folder in 'Below'
for i = 1:numel(belowFolders)
    mouseFolderName = belowFolders(i).name;
    belowMouseFolderPath = fullfile(belowBaseFolderPath, mouseFolderName);
    aboveMouseFolderPath = fullfile(aboveBaseFolderPath, mouseFolderName);
    
    % Check if the corresponding 'Above' mouse folder exists
    if ~isfolder(aboveMouseFolderPath)
        warning('No matching Above folder for %s. Skipping.', mouseFolderName);
        continue;
    end
    
    % Get the list of date subfolders in the current 'Below' folder
    dateFolders = dir(belowMouseFolderPath);
    dateFolders = dateFolders([dateFolders.isdir]);
    dateFolders = dateFolders(~ismember({dateFolders.name}, {'.', '..'}));
    
    % Initialize a table for the current mouse's results (without 'Mouse' column)
    T = table('Size', [0 14], 'VariableTypes', ...
        {'string', 'double', 'double', 'double', 'double', ...
         'double', 'double', 'double', 'double', 'double', 'double', ...
         'double', 'double', 'double'}, ...
        'VariableNames', {'Day', 'AvgReachDistance', 'AvgGraspDistance', ...
         'AvgReachTime', 'AvgGraspTime', 'AvgTotalTime', 'AvgTotalDistance', ...
         'Paw1Distance', 'Paw2Distance', 'Paw3Distance', 'Paw4Distance', ...
         'HandDistance', 'StandardReachDeviation', 'StandardGraspDeviation'});
    
    % Loop through each date folder
    for j = 1:numel(dateFolders)
        dateFolderName = dateFolders(j).name;
        belowDateFolderPath = fullfile(belowMouseFolderPath, dateFolderName);
        aboveDateFolderPath = fullfile(aboveMouseFolderPath, dateFolderName);
               
        % Load only CSV files for the current date folder
        belowTrialFiles = dir(fullfile(belowDateFolderPath, '*.csv'));
        aboveTrialFiles = dir(fullfile(aboveDateFolderPath, '*.csv'));
        
        % Initialize accumulators for the current date
        totalReachDistance = 0;
        totalGraspDistance = zeros(1,4); % Fixed: 4 grasp distances (paw1-4), paw5 is reach
        totalReachTime = 0;
        totalGraspTime = 0;
        numTrials = 0;
        allPawPaths = {[], [], [], [], []};
        allReachPaths = [];
        allGraspPaths = [];
        allInstVelocities = {};
        
        % Analyze each trial for the current date
        for k = 1:numel(belowTrialFiles)
            % Extract the substring (19th to 28th character) from the below file name
            belowFileName = belowTrialFiles(k).name;
            if strlength(belowFileName) < 20
                warning('Below file name %s is too short. Skipping trial.', belowFileName);
                continue;
            end
            belowValue = str2double(belowFileName(19:28));
            
            % Try to find a matching above file
            matchFound = false;
            matchedAboveIndex = -1;
            for m = 1:numel(aboveTrialFiles)
                aboveFileName = aboveTrialFiles(m).name;
                if strlength(aboveFileName) < 28
                    continue;
                end
                aboveValue = str2double(aboveFileName(19:28));
                % Check if the numeric values are within 5.001 of each other
                if abs(belowValue - aboveValue) <= 5.001
                    matchFound = true;
                    matchedAboveIndex = m;
                    break;
                end
            end
            
            if ~matchFound
                warning('No matching above file found for below file %s. Skipping trial.', belowFileName);
                continue;  % Skip this trial if no match is found
            end
            
           % Get full paths
            aboveFile = fullfile(aboveTrialFiles(matchedAboveIndex).folder, aboveTrialFiles(matchedAboveIndex).name);
            belowFile = fullfile(belowTrialFiles(k).folder, belowTrialFiles(k).name);
            
           % === Read Above header ===
            aboveHeaderRaw = readcell(aboveFile, 'Range', '1:3');
            bodyPartsAbove = string(aboveHeaderRaw(2, :));
            
            % Remove paw2knuckle
            colsToRemoveAbove = contains(lower(bodyPartsAbove), 'paw2knuckle');
            
            % Rename paw2tip to paw2
            bodyPartsAbove(contains(lower(bodyPartsAbove), 'paw2tip')) = "paw2";
            
            aboveHeader = aboveHeaderRaw;
            aboveHeader(2, :) = cellstr(bodyPartsAbove);  % convert back to cell
            aboveHeader(:, colsToRemoveAbove) = [];
            
            % Remove paw2knuckle from data
            aboveDataRaw = readmatrix(aboveFile, 'NumHeaderLines', 3);
            aboveData = aboveDataRaw;
            aboveData(:, colsToRemoveAbove) = [];
            
            % === Read Below header ===
            belowHeaderRaw = readcell(belowFile, 'Range', '1:3');
            bodyPartsBelow = string(belowHeaderRaw(2, :));
            
            % Remove paw2knuckle
            colsToRemoveBelow = contains(lower(bodyPartsBelow), 'paw2knuckle');
            
            % Rename paw2tip to paw2
            bodyPartsBelow(contains(lower(bodyPartsBelow), 'paw2tip')) = "paw2";
            
            belowHeader = belowHeaderRaw;
            belowHeader(2, :) = cellstr(bodyPartsBelow);  % convert back to cell
            belowHeader(:, colsToRemoveBelow) = [];
            
            % Remove paw2knuckle from data
            belowDataRaw = readmatrix(belowFile, 'NumHeaderLines', 3);
            belowData = belowDataRaw;
            belowData(:, colsToRemoveBelow) = [];
                                    
            % Define body parts you care about
            targetParts = {'food', 'paw1tip', 'paw1knuckle', 'paw2', 'paw3', 'paw4', 'paw5'};
            
            % Container for this trial's combined data
            combined3DData = [];
            
            % Loop through all columns in Above header
            numCols = size(aboveHeader, 2);

            % Prepare frame numbers as first column
            numFrames = size(aboveData, 1);
            frameNumbers = (1:numFrames)';
            combined3DData = frameNumbers;  % Start with frame numbers
            
            for col = 1:numCols
                partName = aboveHeader{2, col};
                coordType = aboveHeader{3, col};
            
                isTarget = any(contains(lower(partName), targetParts, 'IgnoreCase', true));
            
                if isTarget && strcmp(coordType, 'x')
                    % Matching columns for this part
                    xCol = col;
                    yCol = find(strcmp(aboveHeader(2,:), partName) & strcmp(aboveHeader(3,:), 'y'));
                    likCol = find(strcmp(aboveHeader(2,:), partName) & strcmp(aboveHeader(3,:), 'likelihood'));
            
                    % Paw1 X col for fallback
                    paw1_xCol = find(strcmp(aboveHeader(2,:), 'paw1tip') & strcmp(aboveHeader(3,:), 'x'));
                    paw1_yCol = find(strcmp(aboveHeader(2,:), 'paw1tip') & strcmp(aboveHeader(3,:), 'y'));
            
                    % Find matching Y from Below for Z and new Y
                    belowXCol = find(strcmp(belowHeader(2,:), partName) & strcmp(belowHeader(3,:), 'x'));
                    belowYCol = find(strcmp(belowHeader(2,:), partName) & strcmp(belowHeader(3,:), 'y'));
            
                    if isempty(yCol) || isempty(likCol) || isempty(belowYCol) || isempty(belowXCol)
                        warning('Missing coordinate for %s.', partName);
                        continue;
                    end
            
                    % === Pull data ===
                    X_above = aboveData(:, xCol);
                    Lik = aboveData(:, likCol);
                    X_below = belowData(:, belowXCol); % used for Y substitute
                    Y_below = belowData(:, belowYCol); % used for Z
            
                    % For paw2–paw4, replace:
                    if any(strcmpi(partName, {'paw2', 'paw3', 'paw4'}))
                        X_final = X_above;
                        % For frames where Likelihood <= 0.2, use paw1tip X instead
                        lowLikMask = Lik <= 0.2;
                        X_final(lowLikMask) = aboveData(lowLikMask, paw1_xCol);
            
                        % New Y is X from Below
                        Y_final = X_below;
            
                        % Z is Y from Below
                        Z_final = Y_below;
            
                    else
                        % For other parts keep as usual
                        X_final = X_above;
                        Y_final = aboveData(:, yCol);
                        Z_final = Y_below; % Your original: Below Y as Z
                    end
                
                    try
                        % Attempt to append these columns
                        combined3DData = [combined3DData, X_final, Y_final, Z_final, Lik];
                    catch ME
                        % If an error occurs, print clear info
                        fprintf('Error concatenating data in Mouse: %s, Date: %s\n', mouseFolderName, dateFolderName);
                        fprintf('Below File: %s\n', belowFileName);
                        fprintf('Above File: %s\n', aboveTrialFiles(matchedAboveIndex).name);
                        fprintf('Error Message: %s\n', ME.message);
                        %rethrow(ME);  % Optional: let it stop the script, or comment this to continue
                    end
                end
            end
            
            % Check that combined3DData has at least 24 columns
            if size(combined3DData, 2) < 24
                warning('Trial %d skipped: combined3DData has %d columns instead of 24.', k, size(combined3DData, 2));
                continue;  % Skip this trial
            end
            
            % Call function to find s, maxind, minind, and e
            [s, e, maxind, minind, valid] = startendminmax(combined3DData);
            
            % Skip if invalid indices
            if ~valid || maxind == minind || (s == 1 && e == 1)
                continue;
            end
            
            % Skip if the range is too small
            if maxind == minind || (minind - maxind < 3) || (maxind - s < 3)
                continue;
            end
            
            % Clean data between s and e using the ManILoveData2 function
            cleanedData = DataCleaner(combined3DData(s:e, :));

            % Fixed: Calculate times BEFORE using them
            fps = 150;  % set to your actual video framerate
            reachTime = (maxind - s) / fps;
            graspTime = (minind - maxind) / fps;
            
            try
                paw1tip_interparc = interparc(100, cleanedData(maxind-s+1:minind-s+1, 6), ...
                                                       cleanedData(maxind-s+1:minind-s+1, 7), ...
                                                       cleanedData(maxind-s+1:minind-s+1, 8), 'pchip');
                   
                paw2_interparc = interparc(100, cleanedData(maxind-s+1:minind-s+1, 14), ...
                                                   cleanedData(maxind-s+1:minind-s+1, 15), ...
                                                   cleanedData(maxind-s+1:minind-s+1, 16), 'pchip');
            
                paw3_interparc = interparc(100, cleanedData(maxind-s+1:minind-s+1, 18), ...
                                                   cleanedData(maxind-s+1:minind-s+1, 19), ...
                                                   cleanedData(maxind-s+1:minind-s+1, 20), 'pchip');
            
                paw4_interparc = interparc(100, cleanedData(maxind-s+1:minind-s+1, 22), ...
                                                   cleanedData(maxind-s+1:minind-s+1, 23), ...
                                                   cleanedData(maxind-s+1:minind-s+1, 24), 'pchip');
            
                paw5_interparc = interparc(100, cleanedData(1:maxind-s+1, 26), ...
                                                   cleanedData(1:maxind-s+1, 27), ...
                                                   cleanedData(1:maxind-s+1, 28), 'pchip');
            
            catch
                % If anything fails, mark trial invalid and continue
                fprintf('Error in interparc for trial %d. Skipping.\n', k);
                continue;
            end
            
            % Store all paw paths - Fixed indexing
            allReachPaths = [allReachPaths; paw5_interparc];
            allGraspPaths = [allGraspPaths; paw1tip_interparc];
            
            allPawPaths{1} = [allPawPaths{1}; paw1tip_interparc];
            allPawPaths{2} = [allPawPaths{2}; paw2_interparc];
            allPawPaths{3} = [allPawPaths{3}; paw3_interparc];
            allPawPaths{4} = [allPawPaths{4}; paw4_interparc];
            allPawPaths{5} = [allPawPaths{5}; paw5_interparc];
            
            % Calculate arc lengths and convert from pixels to mm (32 px = 1 mm)
            % Fixed: Removed double scaling
            paw1tip_distance = arclength3d(paw1tip_interparc(:,1), paw1tip_interparc(:,2), paw1tip_interparc(:,3)) / 32;
            paw2_distance = arclength3d(paw2_interparc(:,1), paw2_interparc(:,2), paw2_interparc(:,3)) / 32;
            paw3_distance = arclength3d(paw3_interparc(:,1), paw3_interparc(:,2), paw3_interparc(:,3)) / 32;
            paw4_distance = arclength3d(paw4_interparc(:,1), paw4_interparc(:,2), paw4_interparc(:,3)) / 32;
            paw5_distance = arclength3d(paw5_interparc(:,1), paw5_interparc(:,2), paw5_interparc(:,3)) / 32;
            
            % === Reject trial if any path is longer than 200 mm ===
            % Fixed: Removed undefined paw1knuckle_distance
            pawDistances = [paw1tip_distance, paw2_distance, paw3_distance, paw4_distance, paw5_distance];
            if any(pawDistances > 50)
                fprintf('Skipping trial %d due to paw path length over 50 mm.\n', k);
                continue;  % Skip this trial and go to next loop iteration
            end

            % Accumulate distances
            totalGraspDistance(1) = totalGraspDistance(1) + paw1tip_distance;
            totalGraspDistance(2) = totalGraspDistance(2) + paw2_distance;
            totalGraspDistance(3) = totalGraspDistance(3) + paw3_distance;
            totalGraspDistance(4) = totalGraspDistance(4) + paw4_distance;
            % paw5 is reach movement, not grasp
            
            totalReachDistance = totalReachDistance + paw5_distance;
            
            % Now accumulate times AFTER they've been calculated
            totalReachTime = totalReachTime + reachTime;
            totalGraspTime = totalGraspTime + graspTime;
            
            numTrials = numTrials + 1;

            % === Define your expected part names ===
            partNames = {'food', 'paw1tip', 'paw1knuckle', 'paw2', 'paw3', 'paw4', 'paw5'};
            numParts = numel(partNames);
            
            % === Make sure the size matches ===
            numCoordSets = (size(combined3DData, 2) - 1) / 4;  % Fixed: Subtract 1 for frame column, then divide by 4
            if numCoordSets ~= numParts
                error('Number of parts (%d) does not match columns in combined3DData (%d parts detected).', ...
                    numParts, numCoordSets);
            end
            
            % === Build variable names ===
            varNames = {'Frame'}; % starts with frame index
            
            for iPart = 1:numParts
                varNames{end+1} = sprintf('%s_X', partNames{iPart});
                varNames{end+1} = sprintf('%s_Y', partNames{iPart});
                varNames{end+1} = sprintf('%s_Z', partNames{iPart});
                varNames{end+1} = sprintf('%s_Likelihood', partNames{iPart});
            end
            
            % === Add frame numbers ===
            reachDataWithFrame = cleanedData(1:maxind-s+1, :);
            graspDataWithFrame = cleanedData(maxind-s+1:minind-s+1, :);
            wholeMovementDataWithFrame = cleanedData;  % Whole is already s:e
            
            % === Convert to table ===
            reachTable = array2table(reachDataWithFrame, 'VariableNames', varNames);
            graspTable = array2table(graspDataWithFrame, 'VariableNames', varNames);
            wholeMovementTable = array2table(wholeMovementDataWithFrame, 'VariableNames', varNames);
            
           % === Create output folders grouped by Mouse and Date at baseDirectory ===
            reachFolder = fullfile(baseDirectory, 'Reach data', mouseFolderName, dateFolderName);
            graspFolder = fullfile(baseDirectory, 'Grasp data', mouseFolderName, dateFolderName);
            wholeMovementFolder = fullfile(baseDirectory, 'WholeMovement', mouseFolderName, dateFolderName);

            if ~exist(reachFolder, 'dir'); mkdir(reachFolder); end
            if ~exist(graspFolder, 'dir'); mkdir(graspFolder); end
            if ~exist(wholeMovementFolder, 'dir'); mkdir(wholeMovementFolder); end

            % === Define filenames ===
            reachFileName = fullfile(reachFolder, sprintf('Reach data %s Trial %d.xlsx', dateFolderName, k));
            graspFileName = fullfile(graspFolder, sprintf('Grasp data %s Trial %d.xlsx', dateFolderName, k));
            wholeMovementFileName = fullfile(wholeMovementFolder, ...
            sprintf('WholeMovement %s Trial %d.xlsx', dateFolderName, k));

            % === Write to Excel ===
            writetable(reachTable, reachFileName);
            writetable(graspTable, graspFileName);
            writetable(wholeMovementTable, wholeMovementFileName);

            fprintf('Saved Reach and Grasp for trial %d:\n%s\n%s\n', k, reachFileName, graspFileName);

        end % End trial loop

        % Compute averages per day and append to table T
        if numTrials > 0
            avgRow = {dateFolderName, ...
                totalReachDistance / numTrials, mean(totalGraspDistance) / numTrials, ...
                totalReachTime / numTrials, totalGraspTime / numTrials, ...
                (totalReachTime + totalGraspTime) / numTrials, ...
                (totalReachDistance + sum(totalGraspDistance)) / numTrials, ...
                totalGraspDistance(1) / numTrials, totalGraspDistance(2) / numTrials, ...
                totalGraspDistance(3) / numTrials, totalGraspDistance(4) / numTrials, ...
                totalReachDistance / numTrials, ...
                std(sqrt(sum((allReachPaths - mean(allReachPaths,1)).^2,2))) / 32, ...
                std(sqrt(sum((allGraspPaths - mean(allGraspPaths,1)).^2,2))) / 32};
            newRowTable = cell2table(avgRow, 'VariableNames', T.Properties.VariableNames);
            T = [T; newRowTable];
        end
        
    end % End date folder loop
    
    % Save the table to the current mouse folder
    outputFilePath = fullfile(belowMouseFolderPath, sprintf('%s_paw_analysis_resultsavg3d.xlsx', mouseFolderName));
    writetable(T, outputFilePath);

    fprintf('Results saved for Mouse %s to %s.\n', mouseFolderName, outputFilePath);
end % End mouse folder loop