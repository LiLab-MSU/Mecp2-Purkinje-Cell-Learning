function Eyeblink = funVideoProcess(videoObj)

    numFrames = videoObj.NumFrames;
    Eyeblink = zeros(1, numFrames);

    SE = strel('disk', 5);

    for i = 1:numFrames
        frame = read(videoObj, i);

        bw = frame > 180;         % threshold
        bw = imdilate(bw, SE);    % smooth
        percent = (1 - nnz(bw==0)/numel(bw)) * 100;

        Eyeblink(i) = percent;
    end
end
