function extract_colour_func(srcFile, outDir, newName, vals)
%EXTRACT_COLOUR_FUNC Copy detectProbePixels verbatim out of detectProbes_v1.m into its own file.
%   newName/vals given: same text with only the function name and the six numbers replaced
%   vals = [G_min R_min R_max B_max GminusB area_min]
txt = fileread(srcFile);
i0 = strfind(txt, 'function centers = detectProbePixels(img)');
i1 = strfind(txt, 'function probes = clusterDetections');
assert(numel(i0) == 1 && numel(i1) == 1);
f = txt(i0:i1-1);
f = regexprep(f, '\s+$', '');           % drop trailing blank lines only
f = [f newline];
name = 'detectProbePixels';
if nargin >= 4
    oldMask = 'mask = G>120 & R>60 & R<220 & B<120 & (G>B+40);';
    oldArea = 'mask = bwareaopen(mask, 8);';
    assert(numel(strfind(f, oldMask)) == 1 && numel(strfind(f, oldArea)) == 1);
    f = strrep(f, oldMask, sprintf('mask = G>%d & R>%d & R<%d & B<%d & (G>B+%d);', vals(1:5)));
    f = strrep(f, oldArea, sprintf('mask = bwareaopen(mask, %d);', vals(6)));
    f = strrep(f, 'function centers = detectProbePixels(img)', ['function centers = ' newName '(img)']);
    name = newName;
end
fid = fopen(fullfile(outDir, [name '.m']), 'w'); fwrite(fid, f); fclose(fid);
fprintf('wrote %s\n', fullfile(outDir, [name '.m']));
end
