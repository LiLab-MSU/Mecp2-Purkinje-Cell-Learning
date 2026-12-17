function bestTH = estimateBestThreshold()
    clc;

    %% === Step 1: Select video file ===
    [f, p] = uigetfile({'*.avi'}, 'Select an AVI video for threshold estimation');
    if isequal(f,0)
        disp('No file selected. Exiting.');
        bestTH = NaN;
        return;
    end
    
    videoFile = fullfile(p, f);
    videoObj = VideoReader(videoFile);

    % Read first frame
    frame = read(videoObj, 1);
    if size(frame,3) > 1
        frame = rgb2gray(frame);
    end


    %% === Step 2: Otsu threshold (native MATLAB) ===
    otsuTH = graythresh(frame) * 255;


    %% === Step 3: Histogram valley threshold (smoothed without toolbox) ===
    [counts, bins] = imhist(frame);

    % Smooth histogram using built-in movmean (works in base MATLAB)
    smoothCounts = movmean(counts, 15);

    % Search for valley between intensities 50–200
    searchRange = 50:200;
    [~, localMinIdx] = min(smoothCounts(searchRange));

    valleyTH = bins(localMinIdx + searchRange(1)-1);


    %% === Step 4: Max contrast slope ===
    dCounts = abs(diff(smoothCounts));
    [~, maxSlopeIdx] = max(dCounts);
    slopeTH = bins(maxSlopeIdx);


    %% === Step 5: Weighted recommended threshold ===
    bestTH = round(0.5 * otsuTH + 0.3 * valleyTH + 0.2 * slopeTH);


    %% === Step 6: Print results ===
    fprintf("\n===== Threshold Estimator Results =====\n");
    fprintf("Video file: %s\n", f);
    fprintf("Otsu threshold:\t\t%.1f\n", otsuTH);
    fprintf("Histogram valley:\t%.1f\n", valleyTH);
    fprintf("Contrast slope:\t\t%.1f\n", slopeTH);
    fprintf("Final recommended:\t%.1f\n", bestTH);
    fprintf("======================================\n");


    %% === Step 7: Plot results ===
    figure;
    imhist(frame); hold on;
    xline(otsuTH, 'r', 'LineWidth', 2);
    xline(valleyTH, 'g', 'LineWidth', 2);
    xline(slopeTH, 'c', 'LineWidth', 2);
    xline(bestTH, 'k', 'LineWidth', 3);

    title(sprintf('Threshold Estimation — %s', f), 'Interpreter','none');
    legend('Histogram','Otsu','Valley','Slope','Recommended');
end
