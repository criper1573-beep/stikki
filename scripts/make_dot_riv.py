#!/usr/bin/env python3
"""Write a minimal but real Rive runtime file (major 7) for the Stikki character standard.

The file is a geometric blob with eyes. State machine "Life" on artboard "Sticker"
drives lookX/lookY (pupil blend), hover, click, and mood. Rive artboard Y grows
downward; positive lookY (up, AppKit) moves the pupils toward smaller Y.
"""

from __future__ import annotations

import struct
import sys
from pathlib import Path

# Core type keys from rive-runtime generated headers (format 7).
ARTBOARD = 1
NODE = 2
SHAPE = 3
ELLIPSE = 4
SOLID = 18
FILL = 20
BACKBOARD = 23
KEYED_OBJECT = 25
KEYED_PROPERTY = 26
KEYFRAME_DOUBLE = 30
LINEAR_ANIMATION = 31
STATE_MACHINE = 53
SM_NUMBER = 56
SM_LAYER = 57
SM_TRIGGER = 58
SM_BOOL = 59
ANIMATION_STATE = 61
ANY_STATE = 62
ENTRY_STATE = 63
TRANSITION = 65
TRIGGER_CONDITION = 68
NUMBER_CONDITION = 70
BOOL_CONDITION = 71
BLEND_ANIMATION_1D = 75
BLEND_STATE_1D = 76  # BlendState1DInput: a 1D blend state plus its input id

NAME = 4
PARENT = 5
WIDTH = 7
HEIGHT = 8
X = 13
Y = 14
ROTATION = 15
SCALE_X = 16
SCALE_Y = 17
PATH_W = 20
PATH_H = 21
COLOR = 37
OBJECT_ID = 51
PROPERTY_KEY = 53
ANIM_NAME = 55
FPS = 56
DURATION = 57
LOOP = 59
FRAME = 67
KF_VALUE = 70
SM_NAME = 138
NUMBER_VALUE = 140
BOOL_VALUE = 141
ANIMATION_ID = 149
STATE_TO = 151
FLAGS = 152
INPUT_ID = 155
OP = 156
COMPARE = 157
TRANSITION_DURATION = 158
EXIT_TIME = 160
BLEND_ANIMATION_ID = 165
BLEND_VALUE = 166
BLEND_INPUT = 167
DEFAULT_STATE_MACHINE = 236

ENABLE_EXIT_TIME = 1 << 2
EXIT_TIME_IS_PERCENTAGE = 1 << 3
OP_EQUAL = 0
OP_NOT_EQUAL = 1
OP_LESS = 4
OP_GREATER_OR_EQUAL = 3
LOOP_ONESHOT = 0
LOOP_LOOP = 1


def argb(a: int, r: int, g: int, b: int) -> int:
    return ((a & 255) << 24) | ((r & 255) << 16) | ((g & 255) << 8) | (b & 255)


class Buf:
    def __init__(self) -> None:
        self.raw = bytearray()

    def varuint(self, value: int) -> None:
        if value < 0:
            raise ValueError(value)
        while True:
            byte = value & 0x7F
            value >>= 7
            if value:
                self.raw.append(byte | 0x80)
            else:
                self.raw.append(byte)
                return

    def f32(self, value: float) -> None:
        self.raw += struct.pack("<f", float(value))

    def u32(self, value: int) -> None:
        self.raw += struct.pack("<I", value & 0xFFFFFFFF)

    def string(self, value: str) -> None:
        data = value.encode("utf-8")
        self.varuint(len(data))
        self.raw += data

    def obj(self, type_key: int, props: list[tuple]) -> None:
        self.varuint(type_key)
        for kind, key, value in props:
            self.varuint(key)
            if kind == "u":
                self.varuint(int(value))
            elif kind == "f":
                self.f32(value)
            elif kind == "s":
                self.string(value)
            elif kind == "b":
                self.raw.append(1 if value else 0)
            elif kind == "c":
                self.u32(int(value))
            else:
                raise ValueError(kind)
        self.varuint(0)


def pose(object_id: int, keys: list[tuple[int, float]]) -> list[tuple]:
    """A static linear animation body: one keyframe per property at frame 0."""
    body: list[tuple] = []
    for prop, value in keys:
        body.append((KEYED_OBJECT, [("u", OBJECT_ID, object_id)]))
        body.append((KEYED_PROPERTY, [("u", PROPERTY_KEY, prop)]))
        body.append((KEYFRAME_DOUBLE, [("u", FRAME, 0), ("f", KF_VALUE, value)]))
    return body


def animation(name: str, duration: int, loop: int, keys_blob: list[tuple]) -> list[tuple]:
    head = (
        LINEAR_ANIMATION,
        [
            ("s", ANIM_NAME, name),
            ("u", FPS, 60),
            ("u", DURATION, duration),
            ("u", LOOP, loop),
        ],
    )
    return [head, *keys_blob]


def transition(state_to: int, duration_ms: int = 0, flags: int = 0, exit_time: int = 0) -> tuple:
    props = [("u", STATE_TO, state_to), ("u", TRANSITION_DURATION, duration_ms)]
    if flags:
        props.append(("u", FLAGS, flags))
    if exit_time:
        props.append(("u", EXIT_TIME, exit_time))
    return (TRANSITION, props)


def build() -> bytes:
    out = Buf()
    out.raw += b"RIVE"
    out.varuint(7)  # major
    out.varuint(0)  # minor
    out.varuint(1)  # file id
    out.varuint(0)  # empty property ToC; every property below is a baseline key

    # Object 0 is the artboard. Later component ids follow file order.
    ids: dict[str, int] = {}
    next_id = 1

    def component(type_key: int, props: list[tuple]) -> int:
        nonlocal next_id
        current = next_id
        next_id += 1
        out.obj(type_key, props)
        return current

    out.obj(BACKBOARD, [])
    out.obj(
        ARTBOARD,
        [
            ("s", NAME, "Sticker"),
            ("f", WIDTH, 512),
            ("f", HEIGHT, 512),
            ("f", 11, 0),
            ("f", 12, 0),
            ("u", DEFAULT_STATE_MACHINE, 0),
        ],
    )

    rig = component(NODE, [("s", NAME, "rig"), ("u", PARENT, 0), ("f", X, 256), ("f", Y, 280)])
    head = component(NODE, [("s", NAME, "head"), ("u", PARENT, rig), ("f", X, 0), ("f", Y, 0)])
    ids["rig"] = rig
    ids["head"] = head

    def ellipse(name: str, parent: int, x: float, y: float, w: float, h: float, color: int) -> int:
        shape = component(
            SHAPE,
            [("s", NAME, name), ("u", PARENT, parent), ("f", X, x), ("f", Y, y)],
        )
        fill = component(FILL, [("u", PARENT, shape)])
        component(SOLID, [("u", PARENT, fill), ("c", COLOR, color)])
        component(ELLIPSE, [("u", PARENT, shape), ("f", PATH_W, w), ("f", PATH_H, h)])
        return shape

    coral = argb(255, 232, 112, 74)
    white = argb(255, 255, 250, 244)
    ink = argb(255, 32, 36, 48)
    mouth = argb(255, 176, 64, 48)
    ellipse("body", head, 0, 10, 300, 270, coral)
    eye_l = ellipse("eyeL", head, -78, -36, 86, 96, white)
    eye_r = ellipse("eyeR", head, 78, -36, 86, 96, white)
    pupils = component(NODE, [("s", NAME, "pupils"), ("u", PARENT, head), ("f", X, 0), ("f", Y, -36)])
    ids["pupils"] = pupils
    ids["eyeL"] = eye_l
    ids["eyeR"] = eye_r
    ellipse("pupilL", pupils, -78, 0, 34, 40, ink)
    ellipse("pupilR", pupils, 78, 0, 34, 40, ink)
    ellipse("mouth", head, 0, 70, 64, 28, mouth)

    def hold(name: str, tracks: list[tuple[int, int, float]]) -> int:
        blob: list[tuple] = []
        for object_id, prop, value in tracks:
            blob.extend(pose(object_id, [(prop, value)]))
        # animation() returns objects; we need an index, so write them here.
        return write_animation(name, 1, LOOP_LOOP, blob)

    animations: list[str] = []

    def write_animation(name: str, duration: int, loop: int, blob: list[tuple]) -> int:
        index = len(animations)
        animations.append(name)
        for type_key, props in animation(name, duration, loop, blob):
            out.obj(type_key, props)
        return index

    x_neg = hold("xNeg", [(pupils, X, -42), (head, X, -10)])
    x_pos = hold("xPos", [(pupils, X, 42), (head, X, 10)])
    y_up = hold("yUp", [(pupils, Y, -64)])  # smaller Y is up on a Rive artboard
    y_down = hold("yDown", [(pupils, Y, -8)])
    idle = hold("idle", [(head, SCALE_X, 1), (head, SCALE_Y, 1), (head, Y, 0)])
    happy = hold("happy", [(head, SCALE_X, 1.06), (head, SCALE_Y, 1.08), (head, Y, -14)])
    bored = hold("bored", [(head, SCALE_X, 1), (head, SCALE_Y, 0.86), (head, Y, 22), (head, ROTATION, 0.12)])
    sleepy = hold("sleepy", [(head, SCALE_X, 0.94), (head, SCALE_Y, 0.78), (head, Y, 36)])
    alert = hold("alert", [(head, SCALE_X, 1.04), (head, SCALE_Y, 1.1), (head, Y, -8)])
    hover_on = hold(
        "hoverOn",
        [
            (eye_l, SCALE_X, 1.08),
            (eye_l, SCALE_Y, 1.12),
            (eye_r, SCALE_X, 1.08),
            (eye_r, SCALE_Y, 1.12),
        ],
    )
    hover_off = hold(
        "hoverOff",
        [
            (eye_l, SCALE_X, 1),
            (eye_l, SCALE_Y, 1),
            (eye_r, SCALE_X, 1),
            (eye_r, SCALE_Y, 1),
        ],
    )
    click_rest = hold("clickRest", [(rig, SCALE_X, 1), (rig, SCALE_Y, 1)])

    pop_blob: list[tuple] = []
    for frame, scale in ((0, 1.0), (8, 1.2), (22, 1.0)):
        for prop in (SCALE_X, SCALE_Y):
            pop_blob.append((KEYED_OBJECT, [("u", OBJECT_ID, rig)]))
            pop_blob.append((KEYED_PROPERTY, [("u", PROPERTY_KEY, prop)]))
            pop_blob.append((KEYFRAME_DOUBLE, [("u", FRAME, frame), ("f", KF_VALUE, scale)]))
    click_pop = write_animation("clickPop", 22, LOOP_ONESHOT, pop_blob)

    def blend_layer(name: str, input_id: int, neg_anim: int, pos_anim: int) -> None:
        out.obj(SM_LAYER, [("s", SM_NAME, name)])
        out.obj(ENTRY_STATE, [])
        out.obj(*transition(1))
        out.obj(BLEND_STATE_1D, [("u", BLEND_INPUT, input_id)])
        out.obj(BLEND_ANIMATION_1D, [("u", BLEND_ANIMATION_ID, neg_anim), ("f", BLEND_VALUE, -1)])
        out.obj(BLEND_ANIMATION_1D, [("u", BLEND_ANIMATION_ID, pos_anim), ("f", BLEND_VALUE, 1)])

    def anim_state(animation_id: int) -> None:
        out.obj(ANIMATION_STATE, [("u", ANIMATION_ID, animation_id)])

    def number_condition(input_id: int, op: int, value: float) -> None:
        out.obj(NUMBER_CONDITION, [("u", INPUT_ID, input_id), ("u", OP, op), ("f", COMPARE, value)])

    out.obj(STATE_MACHINE, [("s", ANIM_NAME, "Life")])
    out.obj(SM_NUMBER, [("s", SM_NAME, "lookX"), ("f", NUMBER_VALUE, 0)])
    out.obj(SM_NUMBER, [("s", SM_NAME, "lookY"), ("f", NUMBER_VALUE, 0)])
    out.obj(SM_BOOL, [("s", SM_NAME, "hover"), ("b", BOOL_VALUE, False)])
    out.obj(SM_TRIGGER, [("s", SM_NAME, "click")])
    out.obj(SM_NUMBER, [("s", SM_NAME, "mood"), ("f", NUMBER_VALUE, 0)])

    look_x, look_y, hover, click, mood = 0, 1, 2, 3, 4
    blend_layer("lookX", look_x, x_neg, x_pos)
    blend_layer("lookY", look_y, y_down, y_up)

    # Mood layer. Any-state transitions are ordered so the first match wins.
    out.obj(SM_LAYER, [("s", SM_NAME, "mood")])
    out.obj(ENTRY_STATE, [])
    out.obj(*transition(2))
    out.obj(ANY_STATE, [])
    # states: 0 entry, 1 any, 2 idle, 3 happy, 4 bored, 5 sleepy, 6 alert
    out.obj(*transition(3))
    number_condition(mood, OP_GREATER_OR_EQUAL, 0.5)
    number_condition(mood, OP_LESS, 1.5)
    out.obj(*transition(4))
    number_condition(mood, OP_GREATER_OR_EQUAL, 1.5)
    number_condition(mood, OP_LESS, 2.5)
    out.obj(*transition(5))
    number_condition(mood, OP_GREATER_OR_EQUAL, 2.5)
    number_condition(mood, OP_LESS, 3.5)
    out.obj(*transition(6))
    number_condition(mood, OP_GREATER_OR_EQUAL, 3.5)
    number_condition(mood, OP_LESS, 4.5)
    out.obj(*transition(2))
    number_condition(mood, OP_LESS, 0.5)
    anim_state(idle)
    anim_state(happy)
    anim_state(bored)
    anim_state(sleepy)
    anim_state(alert)

    out.obj(SM_LAYER, [("s", SM_NAME, "hover")])
    out.obj(ENTRY_STATE, [])
    out.obj(*transition(2))
    out.obj(ANY_STATE, [])
    out.obj(*transition(3))
    out.obj(BOOL_CONDITION, [("u", INPUT_ID, hover), ("u", OP, OP_EQUAL)])
    out.obj(*transition(2))
    out.obj(BOOL_CONDITION, [("u", INPUT_ID, hover), ("u", OP, OP_NOT_EQUAL)])
    anim_state(hover_off)
    anim_state(hover_on)

    out.obj(SM_LAYER, [("s", SM_NAME, "click")])
    out.obj(ENTRY_STATE, [])
    out.obj(*transition(2))
    out.obj(ANY_STATE, [])
    out.obj(*transition(3, duration_ms=40))
    out.obj(TRIGGER_CONDITION, [("u", INPUT_ID, click)])
    anim_state(click_rest)
    anim_state(click_pop)
    out.obj(
        *transition(
            2,
            duration_ms=90,
            flags=ENABLE_EXIT_TIME | EXIT_TIME_IS_PERCENTAGE,
            exit_time=100,
        )
    )

    # Silence unused-name lint for the index list in case of future edits.
    assert animations[click_pop] == "clickPop"
    return bytes(out.raw)


def main() -> None:
    data = build()
    root = Path(__file__).resolve().parents[1]
    targets = [
        root / "App" / "Sources" / "Stikki" / "Resources" / "Dot.riv",
        root / "StikkiCore" / "Tests" / "StikkiCoreTests" / "Fixtures" / "Dot.riv",
    ]
    for path in targets:
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_bytes(data)
        print(f"wrote {path} ({len(data)} bytes)")


if __name__ == "__main__":
    main()
