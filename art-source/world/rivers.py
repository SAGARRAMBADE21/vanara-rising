"""Landscape physics shared by the world and the ranges around it."""
import numpy as np
from scipy import ndimage as nd, sparse
from scipy.sparse.linalg import spsolve_triangular as solve


def rivers_cut(h, up, fixed, cell, rounds, k, creep=0.2):
    """Land rises (`up`, metres a round) while every river cuts down by the root of the area it drains (stream power law).
    Each round solves the whole drainage tree at once, from the sea to the crests."""
    m = h.shape[0]
    n, ids = m * m, np.arange(m * m).reshape(m, m)
    r = np.random.default_rng(m)
    for _ in range(rounds):
        best, to = np.full((m, m), 1e-5, np.float32), ids.copy()
        for dy, dx in ((0, 1), (0, -1), (1, 0), (-1, 0), (1, 1), (1, -1), (-1, 1), (-1, -1)):
            fall = (h - np.roll(h, (-dy, -dx), (0, 1))) / (cell * np.hypot(dy, dx))
            fall = fall * (0.72 + 0.56 * r.random((m, m), np.float32))      # so that valleys do not follow the grid
            better = fall > best
            best = np.where(better, fall, best)
            to = np.where(better, np.roll(ids, (-dy, -dx), (0, 1)), to)
        to = np.where(fixed, ids, to).ravel()
        order = np.argsort(h.ravel(), kind="stable")          # low to high: a cell's receiver always comes before it
        rank = np.empty(n, int)
        rank[order] = np.arange(n)
        me, down = np.arange(n), rank[to[order]]
        flows = down != me
        tree = sparse.csr_matrix((np.ones(flows.sum()), (down[flows], me[flows])), (n, n))
        area = solve(sparse.identity(n, format="csr") - tree, np.full(n, cell * cell), lower=False, unit_diagonal=True)
        f = np.where(flows, k * np.sqrt(area) / cell, 0)
        keep = sparse.csr_matrix((np.concatenate([1 + f, -f[flows]]), (np.concatenate([me, me[flows]]), np.concatenate([me, down[flows]]))), (n, n))
        rise = np.where(fixed, 0, up).ravel()[order]
        new = solve(keep, h.ravel()[order] + rise, lower=True)
        h = new[rank].reshape(m, m).astype(np.float32)
        steep = nd.gaussian_filter(h, 0.5)                     # soil creeps, so crests are not single points
        h = np.where(fixed, h, h * (1 - creep) + steep * creep)
    return h
