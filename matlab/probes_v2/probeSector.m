function id = probeSector(x, y)
%PROBESECTOR ERC sector name for a position (x = East, y = North, metres from the marker).
%   Unchanged from detectProbes_v1. Returns '' outside the 20-cell map.
    persistent M
    if isempty(M)
        cells = {
            0  2 'A1';  0  1 'A2';  1  1 'A3';  1  0 'A4';  2  0 'A5';
            2 -1 'B1';  1 -1 'B2';  1 -2 'B3';  0 -2 'B4';  0 -3 'B5';
           -1 -3 'C1'; -1 -2 'C2'; -2 -2 'C3'; -2 -1 'C4'; -3 -1 'C5';
           -3  0 'D1'; -2  0 'D2'; -2  1 'D3'; -1  1 'D4'; -1  2 'D5'};
        M = containers.Map('KeyType', 'char', 'ValueType', 'char');
        for k = 1:size(cells, 1)
            M(sprintf('%d,%d', cells{k,1}, cells{k,2})) = cells{k,3};
        end
    end
    key = sprintf('%d,%d', floor(x/0.5), floor(y/0.5));
    if isKey(M, key), id = M(key); else, id = ''; end
end
