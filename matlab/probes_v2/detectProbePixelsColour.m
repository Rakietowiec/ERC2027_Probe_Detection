function centers = detectProbePixelsColour(I)
%DETECTPROBEPIXELSCOLOUR Probe pixel centres from colour thresholding (the detector from
%   detectProbes_v1, unchanged). Takes a full-resolution RGB image and returns Nx2 pixel
%   centres in full-resolution coordinates. Works at half resolution internally, as v1 did.
%   This is the slot where a YOLO-OBB detector can be dropped in later.
    img = imresize(I, 0.5);
    R = img(:,:,1); G = img(:,:,2); B = img(:,:,3);
    mask = G > 120 & R > 60 & R < 220 & B < 120 & (G > B + 40);
    mask = bwareaopen(mask, 8);
    st = regionprops(mask, 'Centroid');
    centers = zeros(numel(st), 2);
    for i = 1:numel(st), centers(i, :) = st(i).Centroid; end
    centers = 2 * centers - 0.5;                     % half-res -> full-res pixel coordinates
end
