% Can MATLAB load the YOLO-OBB ONNX model? (needs the "Deep Learning Toolbox Converter for ONNX Model Format" add-on)
f = getenv('ONNX_MODEL'); if isempty(f), f = fullfile(getenv('HOME'), 'yolo_runs', 'smoke', 'weights', 'best.onnx'); end
v = ver; n = {v.Name}; fprintf('Deep Learning Toolbox: %d\n', any(strcmp(n, 'Deep Learning Toolbox')));
try
    sp = matlabshared.supportpkg.getInstalled; if ~isempty(sp), fprintf('support packages: %s\n', strjoin({sp.Name}, ', ')); else, disp('support packages: none'); end
catch, disp('support package list unavailable'); end
fprintf('importNetworkFromONNX on path: %d\n', exist('importNetworkFromONNX') > 0);
try
    net = importNetworkFromONNX(f);
    fprintf('ONNX IMPORT OK: %s, %d layers\n', class(net), numel(net.Layers));
    X = dlarray(single(rand(640, 640, 3)), 'SSC');
    Y = predict(net, X); fprintf('forward pass OK, output size %s\n', mat2str(size(Y)));
catch e
    fprintf('ONNX IMPORT FAILED: %s\n%s\n', e.identifier, e.message);
end
