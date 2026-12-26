"""Gym wear of the draped wardrobe (W28): a plain halter crop, running shorts bound in white, jersey shorts with a drawstring.
Both shorts are cut by drape_brief.brief: the front one closed panel, the legs level."""
import numpy as np

import drape_bows as bows
import drape_brief as brief
import drape_check as dc
from drape_body import ease
from drape_halter import halter_top
from drape_net import noise, ridge, stitches
from drape_seat import straightened

BAND = 0.030  # metres the elastic band at the waist is wide
FLAT = np.array([[0, 0], [45, 0.001], [90, 0.010], [135, 0.001], [180, 0]])  # the leg line, a little higher at the side


def band(s, d):
    """The drawn-in elastic of a waistband: narrow gathers between two rows of stitches."""
    on = ease(BAND, BAND - 0.003, d) * ease(0, 0.003, d)
    return on * (0.00045 * np.sin(s * 2 * np.pi / 0.0052 + 1.2 * noise(s, d * 0.3, 0.05, 6)) + 0.0002 * stitches(s, d, BAND / 3) + 0.0002 * stitches(s, d, 2 * BAND / 3)) - 0.0005 * ridge(d, BAND, 0.0009)


def running(t0, t1, side, outside):
    """Smooth sports cloth: white piping round the leg and up the side."""
    waist = (lambda t: t - t0) if outside else (lambda t: 9.0 + 0 * t)
    by = (lambda s: np.abs(s - side)) if outside else (lambda s: 9.0 + 0 * s)
    leg = lambda t: t1 - t
    pipe = lambda s, t: np.maximum(ease(0.0052, 0.0044, leg(t)), ease(0.0040, 0.0033, by(s)) * (waist(t) > BAND))
    return {"detail": lambda s, t: band(s, waist(t)) + 0.0005 * pipe(s, t) + 0.0002 * stitches(s, leg(t), 0.0075) + 0.00010 * noise(s, t, 0.05, 3),
            "second": pipe, "ink": lambda s, t: 0.35 * ridge(leg(t), 0.0056, 0.0005) + 0.35 * ridge(by(s), 0.0043, 0.0005) * (waist(t) > BAND) + 0.35 * ridge(waist(t), BAND, 0.0007)}


def jersey(t0, t1, side, outside):
    """Soft jersey: a deep hem sewn with two rows, a plain seam at the side."""
    waist = (lambda t: t - t0) if outside else (lambda t: 9.0 + 0 * t)
    by = (lambda s: np.abs(s - side)) if outside else (lambda s: 9.0 + 0 * s)
    leg = lambda t: t1 - t
    return {"detail": lambda s, t: band(s, waist(t)) + 0.0004 * ease(0.0205, 0.0190, leg(t)) + 0.00024 * (stitches(s, leg(t), 0.0165) + stitches(s, leg(t), 0.0135)) + 0.0004 * np.exp(-(by(s) / 0.0018) ** 2) * np.where(by(s) < 0.0005, -0.6, 1)
            + 0.00022 * noise(s, t * 0.6, 0.040, 8),
            "ink": lambda s, t: 0.3 * ridge(leg(t), 0.0205, 0.0006) + 0.5 * ridge(by(s), 0, 0.0006) + 0.35 * ridge(waist(t), BAND, 0.0007)}


def shorts(D, poses, shapes, low, sew, room, top):
    got, at = brief.brief(D, D.waist - top, 0.0042, low=low, leg=FLAT, name="gym", sew=sew, room=room)
    for q in got:
        q.least = 0.96  # where the legs part the one would shade the other
    seam, halves = D.crotch - brief.DROP, [k for k, q in enumerate(got) if "_out" in q.name]
    over = lambda at_, crown, deep=0.0, low=D.crotch: straightened([got[k] for k in halves], at_, lambda q, p: q.normals(p), low, seam, crown, 5, deep)
    brief.shaped(D, got, at, poses, shapes, 0.0042, ball=0.14, even=22)
    for n, p in shapes.items():  # over her seat they go straight from side to side, as the brief does
        there = [dc.pose(got[k].shapes[n].reshape(-1, 3), got[k].w.reshape(-1, got[k].w.shape[-1]), poses[p]).reshape(got[k].p.shape) for k in halves]
        for k, y in zip(halves, over(there, 0.0050, low=seam + 0.018 if n == "Sit" else D.crotch)):
            got[k].shapes[n] = dc.unpose(y.reshape(-1, 3), got[k].w.reshape(-1, got[k].w.shape[-1]), poses[p]).reshape(y.shape)
    for k, y in zip(halves, over([got[k].p for k in halves], 0.0050, 0.0040)):
        q, x = got[k], y  # 3.5 mm of ease over the front of her thighs, or a leg put out to the side comes through there
        on = ease(0.050, 0.092, np.abs(x[..., 0])) * ease(D.crotch - 0.130, D.crotch - 0.095, x[..., 1]) * ease(D.crotch + 0.065, D.crotch + 0.025, x[..., 1]) * ease(0.02, 0.07, x[..., 2] - D.middle(x[..., 1]))
        q.p = y + q.normals(y) * (0.0035 * on)[..., None]
    for q in got:
        q.n = q.normals(q.p)
    return brief.joined(brief.weld(got, at), at, shapes)


def running_shorts(D, poses, shapes):
    return shorts(D, poses, shapes, 0.128, running, 0.004, 0.058)


def jersey_shorts(D, poses, shapes):
    got = shorts(D, poses, shapes, 0.138, jersey, 0.006, 0.062)
    left = got[0]
    at, ahead = left.p[3 + 7, 0] + left.n[3 + 7, 0] * 0.001, left.n[3 + 7, 0]
    tie = bows.stick(bows.bow("cord", at, ahead, left.w[10, 0], 0.026, 0.0085, 0.085, None, droop=0.45, seed=6), [(q.p, q.shapes) for q in (got[0], got[2])])
    for q in tie:
        q.ahead, q.second = 1.2, (lambda s, t: np.ones(np.broadcast(s, t).shape))
    return got + tie


def crop(D):
    """The halter without its bows: the straps end in one flat knot at the nape."""
    return [q for q in halter_top(D) if "bow" not in q.name or q.name == "nbow_knot"]
