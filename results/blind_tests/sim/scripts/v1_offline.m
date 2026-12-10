function probes = v1_offline(frameDir, outFile)
% Last year's detectProbes_v1 (matlab/detectProbes_v1.m) applied to frames saved by a flight, instead of
% frames grabbed live. Everything below the frame source is copied unchanged from detectProbes_v1.m:
% the 0.5 downscale, camera intrinsics, ArUco marker 101 pose, detectProbePixels, the pixel-to-metres maths,
% clusterDetections(…, 0.25) and probeSector.
    W=1920; H=1080; hfov=1.5708;
    fx=(W/2)/tan(hfov/2); fy=fx; cx=W/2; cy=H/2;
    scale = 0.5;
    fxs=fx*scale; fys=fy*scale;
    intr = cameraIntrinsics([fxs fys],[cx*scale cy*scale],[H*scale W*scale]);
    dict = "DICT_ARUCO_ORIGINAL";
    markerSize = 0.15;

    F = dir(fullfile(frameDir, '*.png'));
    detections = [];
    for k = 1:numel(F)
        img = imread(fullfile(frameDir, F(k).name));
        imgS = imresize(img, scale);
        try
            [ids,locs,poses] = readArucoMarker(imgS,dict,intr,markerSize);
        catch
            ids=[];
        end
        if isempty(ids), continue; end
        k101 = find(ids==101,1);
        if isempty(k101), continue; end
        t = poses(k101).Translation;
        h = t(3);
        cM = mean(locs(:,:,k101),1);
        centers = detectProbePixels(imgS);
        for i = 1:size(centers,1)
            du = centers(i,1) - cM(1);
            dv = centers(i,2) - cM(2);
            probeZ = 0.10;
            hEff   = h - probeZ;
            camX = du * hEff / fxs;
            camY = dv * hEff / fys;
            mE =  camX;
            mN =  camY;
            detections(end+1,:) = [mN, mE]; %#ok<AGROW>
        end
    end
    probes = clusterDetections(detections, 0.25);
    fid = fopen(outFile, 'w');
    fprintf(fid, 'N,E,n,sector\n');
    for i = 1:numel(probes)
        probes(i).sector = probeSector(probes(i).E, probes(i).N);
        fprintf(fid, '%.4f,%.4f,%d,%s\n', probes(i).N, probes(i).E, probes(i).n, probes(i).sector);
    end
    fclose(fid);
    fprintf('v1: %d frames, %d single-frame detections, %d probes reported\n', numel(F), size(detections,1), numel(probes));
end

function centers = detectProbePixels(img)
    R=img(:,:,1); G=img(:,:,2); B=img(:,:,3);
    mask = G>120 & R>60 & R<220 & B<120 & (G>B+40);
    mask = bwareaopen(mask, 8);
    st = regionprops(mask,'Centroid');
    centers = zeros(numel(st),2);
    for i=1:numel(st), centers(i,:)=st(i).Centroid; end
end

function probes = clusterDetections(det, thr)
    probes = struct('N',{},'E',{},'n',{});
    if isempty(det), return; end
    used = false(size(det,1),1);
    for i=1:size(det,1)
        if used(i), continue; end
        dist = hypot(det(:,1)-det(i,1), det(:,2)-det(i,2));
        grp = dist<thr & ~used;
        used(grp)=true;
        P = det(grp,:);
        probes(end+1) = struct('N',median(P(:,1)),'E',median(P(:,2)),'n',sum(grp)); %#ok<AGROW>
    end
end

function id = probeSector(x, y)
    persistent M
    if isempty(M)
        cells = {
            0  2 'A1';  0  1 'A2';  1  1 'A3';  1  0 'A4';  2  0 'A5';
            2 -1 'B1';  1 -1 'B2';  1 -2 'B3';  0 -2 'B4';  0 -3 'B5';
           -1 -3 'C1'; -1 -2 'C2'; -2 -2 'C3'; -2 -1 'C4'; -3 -1 'C5';
           -3  0 'D1'; -2  0 'D2'; -2  1 'D3'; -1  1 'D4'; -1  2 'D5'};
        M = containers.Map('KeyType','char','ValueType','char');
        for k=1:size(cells,1)
            M(sprintf('%d,%d',cells{k,1},cells{k,2}))=cells{k,3};
        end
    end
    key = sprintf('%d,%d', floor(x/0.5), floor(y/0.5));
    if isKey(M,key), id=M(key); else, id=''; end
end
