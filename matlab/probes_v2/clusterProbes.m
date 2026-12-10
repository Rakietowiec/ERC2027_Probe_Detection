function probes = clusterProbes(NE, radius, minSupport, groups, minGroups)
%CLUSTERPROBES Merge per-frame detections into one estimate per probe.
%   probes = clusterProbes(NE) groups the Nx2 [North East] detections with a median
%   mean-shift (radius 0.3 m), so each probe ends up as one cluster regardless of the
%   order detections arrived in, and drops clusters seen fewer than minSupport (3) times,
%   which removes one-off false detections.
%   clusterProbes(NE, radius, minSupport, groups, minGroups) also drops clusters whose detections
%   come from fewer than minGroups distinct groups (groups: one label per detection, e.g. the
%   waypoint). detectProbes_v2 uses waypoints and minGroups = 2: its 3 frames per waypoint are
%   taken while hovering, so one hover alone would otherwise meet minSupport (separate check,
%   6 Dec 2026).
%   Returns a struct array with fields N, E (median position), n (detections used) and
%   nGroups (distinct groups among them).
    if nargin < 2 || isempty(radius), radius = 0.3; end
    if nargin < 3 || isempty(minSupport), minSupport = 3; end
    if nargin < 4 || isempty(groups), groups = (1:size(NE, 1))'; end
    if nargin < 5 || isempty(minGroups), minGroups = 1; end
    groups = groups(:);
    probes = struct('N', {}, 'E', {}, 'n', {}, 'nGroups', {});
    if isempty(NE), return; end
    M = NE;
    for it = 1:50
        Mn = M;
        for i = 1:size(M, 1)
            nb = hypot(NE(:,1) - M(i,1), NE(:,2) - M(i,2)) < radius;
            if any(nb), Mn(i, :) = median(NE(nb, :), 1); end
        end
        moved = max(abs(Mn - M), [], 'all');
        M = Mn;
        if moved < 1e-4, break; end
    end
    lab = zeros(size(M, 1), 1); c = 0;
    for i = 1:size(M, 1)
        if lab(i), continue; end
        c = c + 1;
        lab(hypot(M(:,1) - M(i,1), M(:,2) - M(i,2)) < radius/2 & lab == 0) = c;
    end
    for j = 1:c
        P = NE(lab == j, :); nG = numel(unique(groups(lab == j)));
        if size(P, 1) < minSupport || nG < minGroups, continue; end
        probes(end+1) = struct('N', median(P(:,1)), 'E', median(P(:,2)), 'n', size(P, 1), 'nGroups', nG); %#ok<AGROW>
    end
    [~, order] = sort([probes.n], 'descend'); probes = probes(order);
end
