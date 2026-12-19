function [CleanData] = DataCleaner(BadData)
    CleanData = BadData;  % Start with a copy
    numRows = size(CleanData, 1);

    % ------------------------------------
    % 0️⃣ FIRST: Fill NaNs from pre-filtering
    % ------------------------------------
    
    numParts = 7;           % food + paw1tip + paw1knuckle + paw2–paw5
    colsPerPart = 4;        % X,Y,Z,Likelihood
    
    % Fill NaNs in coordinate columns with proper interpolation
    for p = 0:numParts-1
        baseCols = 2 + p * colsPerPart;  % X column for this part
        coordCols_part = baseCols:(baseCols+2);  % X,Y,Z columns for this part
        
        for coordCol = coordCols_part
            if coordCol <= size(CleanData, 2)
                % Use linear interpolation with nearest-neighbor extrapolation for edges
                CleanData(:, coordCol) = fillmissing(CleanData(:, coordCol), 'linear', 'EndValues', 'nearest');
                
                % If still NaNs (entire column was NaN), use forward/backward fill
                if any(isnan(CleanData(:, coordCol)))
                    CleanData(:, coordCol) = fillmissing(CleanData(:, coordCol), 'previous');
                    CleanData(:, coordCol) = fillmissing(CleanData(:, coordCol), 'next');
                end
                
                % Last resort: fill with column mean (shouldn't happen)
                if any(isnan(CleanData(:, coordCol)))
                    colMean = mean(CleanData(:, coordCol), 'omitnan');
                    if ~isnan(colMean)
                        CleanData(isnan(CleanData(:, coordCol)), coordCol) = colMean;
                    else
                        CleanData(isnan(CleanData(:, coordCol)), coordCol) = 0;
                    end
                end
            end
        end
    end
    
    % ------------------------------------
    % 1️⃣ LIKELIHOOD FILTERING (for remaining low confidence points)
    % ------------------------------------
    % Replace very low likelihood points with previous good points
    for p = 0:numParts-1
        baseCols = 2 + p * colsPerPart;  % X column for this part
        likCol = baseCols + 3;           % Likelihood column for this part
        coordCols_part = baseCols:(baseCols+2);  % X,Y,Z columns for this part
        
        if likCol <= size(CleanData, 2)
            % Find the last good point for initialization
            lastGoodRow = 1;
            for i = 1:numRows
                if CleanData(i, likCol) > 0.3
                    lastGoodRow = i;
                    break;
                end
            end
            
            % Go through each row and replace very low likelihood points
            for i = 2:numRows  % Start from row 2
                if CleanData(i, likCol) < 0.05  % Very conservative threshold
                    % Replace with last good point + 1 (to avoid duplicates for interparc)
                    CleanData(i, coordCols_part) = CleanData(lastGoodRow, coordCols_part) + 1;
                else
                    % This is a good point, update lastGoodRow if likelihood > 0.3
                    if CleanData(i, likCol) > 0.3
                        lastGoodRow = i;
                    end
                end
            end
        end
    end

    % ------------------------------------
    % SETUP FOR GEOMETRIC CLEANING
    % ------------------------------------
    % More conservative thresholds since data is already pre-filtered
    threshold_jump = 15;    % Increased from 10 (less aggressive)
    threshold_diff = 80;    % Increased from 60 (less aggressive)
    threshold_dist = 120;   % Increased from 80 (less aggressive)

    % More reasonable boundaries for X and Z
    lowerBound = 50;        % More permissive
    upperBound = 800;       % More permissive

    % ------------------------------------
    % DETERMINE WHICH COLUMNS TO FIX
    % ------------------------------------
    coordCols = [];
    for p = 0:numParts-1
        base = 2 + p * colsPerPart;  % Frame is column 1
        if base + 2 <= size(CleanData, 2)
            coordCols = [coordCols, base:(base+2)];  % X,Y,Z only
        end
    end

    % ------------------------------------
    % 2️⃣ PRE-CLEAN: BLANK extreme outliers with interpolation
    % ------------------------------------
    for p = 0:numParts-1
        baseCols = 2 + p * colsPerPart;
        if baseCols + 2 <= size(CleanData, 2)
            for i = 4:numRows  % Leave first 3 frames alone
                xVal = CleanData(i, baseCols);
                zVal = CleanData(i, baseCols + 2);

                if (xVal > upperBound || xVal < lowerBound) || ...
                   (zVal > upperBound || zVal < lowerBound)
                    % Set to NaN and interpolate immediately
                    CleanData(i, baseCols:baseCols+2) = NaN;
                    
                    % Interpolate this outlier
                    for coordCol = baseCols:(baseCols+2)
                        CleanData(:, coordCol) = fillmissing(CleanData(:, coordCol), 'linear', 'EndValues', 'nearest');
                    end
                end
            end
        end
    end

    % ------------------------------------
    % 3️⃣ Conservative spike filter (MAX 2 iterations)
    % ------------------------------------
    for col = coordCols
        if col <= size(CleanData, 2)
            loopCount = 0;
            changed = true;

            while changed && loopCount < 2  % Reduced from 3
                diffs = diff(CleanData(:, col));
                jumpIndices = find(abs(diffs) > threshold_jump);
                changed = ~isempty(jumpIndices);
                loopCount = loopCount + 1;

                for j = 1:length(jumpIndices)
                    idx = jumpIndices(j);

                    if idx > 1 && idx < numRows - 1
                        a = CleanData(idx, col);
                        b = CleanData(idx + 2, col);

                        if ~isnan(a) && ~isnan(b)
                            CleanData(idx + 1, col) = (a + b) / 2;
                        elseif ~isnan(a)
                            CleanData(idx + 1, col) = a;
                        elseif ~isnan(b)
                            CleanData(idx + 1, col) = b;
                        end
                    end
                end
            end

            % Light smoothing only (reduced aggressiveness)
            try
                CleanData(:, col) = movmean(CleanData(:, col), 3, 'omitnan');
            catch
                % If smoothing fails, skip it
            end
        end
    end

    % ------------------------------------
    % 4️⃣ Conservative 3D trajectory fix
    % ------------------------------------
    for p = 0:numParts-1
        baseCols = 2 + p * colsPerPart;
        if baseCols + 2 <= size(CleanData, 2)
            thisXYZ = CleanData(:, baseCols:baseCols+2);
            dXYZ = diff(thisXYZ, 1, 1);
            dist3D = sqrt(sum(dXYZ.^2, 2));

            bigJumpIdx = find(dist3D > threshold_dist);

            for i = 1:length(bigJumpIdx)
                idx = bigJumpIdx(i);
                nextIdx = idx + 1;

                if nextIdx <= numRows && idx > 2 && all(~isnan(thisXYZ(idx-2:idx, :)), 'all')
                    % More conservative trajectory prediction
                    Vprev = thisXYZ(idx, :) - thisXYZ(idx - 1, :);
                    
                    if norm(Vprev) > 0 && ~any(isnan(Vprev))
                        % Use only the immediate previous velocity (more conservative)
                        newPoint = thisXYZ(idx, :) + 0.5 * Vprev;  % Reduced magnitude
                    else
                        % Very small adjustment
                        newPoint = thisXYZ(idx, :) + [0.1 0.1 0.1];
                    end

                    CleanData(nextIdx, baseCols:baseCols+2) = newPoint;
                end
            end
        end
    end

    % ------------------------------------
    % 5️⃣ Remove exact duplicates (conservative)
    % ------------------------------------
    for p = 0:numParts-1
        baseCols = 2 + p * colsPerPart;
        if baseCols + 2 <= size(CleanData, 2)
            for i = 2:numRows  % Start from frame 2
                if all(CleanData(i, baseCols:baseCols+2) == CleanData(i - 1, baseCols:baseCols+2))
                    % Very small random displacement to avoid exact duplicates
                    CleanData(i, baseCols:baseCols+2) = CleanData(i, baseCols:baseCols+2) + ...
                        0.01 * randn(1, 3);  % Much smaller than original 0.5
                end
            end
        end
    end

    % ------------------------------------
    % 6️⃣ Final check: no remaining NaNs
    % ------------------------------------
    for col = coordCols
        if col <= size(CleanData, 2)
            if any(isnan(CleanData(:, col)))
                % Final interpolation
                CleanData(:, col) = fillmissing(CleanData(:, col), 'linear', 'EndValues', 'nearest');
                
                % If still NaNs, use forward fill
                if any(isnan(CleanData(:, col)))
                    CleanData(:, col) = fillmissing(CleanData(:, col), 'previous');
                    CleanData(:, col) = fillmissing(CleanData(:, col), 'next');
                end
            end
        end
    end
end