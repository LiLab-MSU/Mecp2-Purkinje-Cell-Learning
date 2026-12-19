function len = arclength3d(x, y, z)
% Compute cumulative 3D Euclidean arc length along (x, y, z)
dx = diff(x(:));
dy = diff(y(:));
dz = diff(z(:));
len = sum(sqrt(dx.^2 + dy.^2 + dz.^2), 'omitnan');
end