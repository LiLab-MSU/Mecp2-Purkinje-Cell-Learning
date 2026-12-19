function [s, e, maxind, minind, valid] = find_grab_pointsnoknucks(data)
    valid = true;

    % Extract relevant columns
    foodX = data(:, 2);
    foodY = data(:, 3);
    foodZ = data(:, 4);
    foodLik = data(:, 5);

    paw1tX = data(:, 6);
    paw1tY = data(:, 7);
    paw1tZ = data(:, 8);
    paw1tLik = data(:, 9);

    nFrames = size(data, 1);

    % --- Average food X position from first 300 frames ---
    framesForBaseline = min(300, nFrames);
    foodXmean = mean(foodX(1:framesForBaseline), 'omitnan');

    fprintf('Food average X: %.2f\n', foodXmean);

    % --- Find last frame with high food likelihood ---
    lastFoodFrame = find(foodLik > 0.8, 1, 'last');

    if isempty(lastFoodFrame)
        fprintf('No valid food present frame found.\n');
        valid = false;
        s = 1; e = 1; maxind = 1; minind = 1;
        return;
    end

    % --- Define search window: ~100 frames back from last food frame ---
    searchStart = max(lastFoodFrame - 100, 1);

    % --- Move forward to find first point where paw1tip X gets within 300 px ---
    s = 1;
    found = false;

    for i = searchStart:(lastFoodFrame - 3)
        if paw1tLik(i) > 0.4
            dX = abs(paw1tX(i) - foodXmean);
            if dX < 300
                % Check next 3 frames for consistent approach
                approach = true;
                for j = 0:2
                    if (paw1tY(i + j) - foodXmean) * (paw1tY(i + j + 1) - foodXmean) > 0
                        continue; % same sign → still moving toward food
                    else
                        approach = false;
                        break;
                    end
                end

                if approach
                    s = i;
                    found = true;
                    break;
                end
            end
        end
    end

    if ~found
        fprintf('No valid start found with paw approaching food X.\n');
        valid = false;
        s = 1; e = 1; maxind = 1; minind = 1;
        return;
    end

    % --- Find E ---
    e = s + 80;
    if e > nFrames
        e = nFrames;
    end

    if e <= s
        valid = false;
        maxind = 1; minind = 1;
        return;
    end

    % --- Use x and y for max/min angle ---
    [maxind, minind] = find_max_and_min_angle_xy(data, s, e);

    if maxind == minind || (minind - maxind < 2) || (e - s > 800)
        valid = false;
    end
end


function [maxind, minind, angles] = find_max_and_min_angle_xy(data, s, e)
    % Validate s and e range
    if s < 1 || e > size(data, 1) || s >= e
        maxind = s;
        minind = e;
        angles = [];
        return;
    end

    data_to_clean = data(s:e, :);
    cleaned_data = DataCleaner(data_to_clean);

    paw1x = cleaned_data(:, 6);
    paw1y = cleaned_data(:, 7);

    paw1kx = cleaned_data(:, 10);
    paw1ky = cleaned_data(:, 11);

    handx = cleaned_data(:, 26);
    handy = cleaned_data(:, 27);

    vector1 = [paw1x - paw1kx, paw1y - paw1ky];
    vector2 = [handx - paw1kx, handy - paw1ky];

    num_frames = size(vector1, 1);
    angles = nan(num_frames, 1);

    for i = 1:num_frames
        u = vector1(i, :);
        v = vector2(i, :);
        norm_u = norm(u);
        norm_v = norm(v);

        if norm_u > 0 && norm_v > 0
            dot_product = dot(u, v);
            dot_product = max(min(dot_product / (norm_u * norm_v), 1), -1);
            angles(i) = acosd(dot_product);
        else
            angles(i) = NaN;
        end
    end

    angles = smoothdata(angles, 'movmean', 3);

    [~, maxind_relative] = max(angles);
    maxind = s + maxind_relative - 1;

    if maxind_relative < num_frames
        valid_angles = angles(maxind_relative:end);
        valid_angles(isnan(valid_angles)) = inf;
        [~, minind_relative] = min(valid_angles);
        minind = maxind + minind_relative - 1;
    else
        minind = maxind;
    end
end
