"""Level-1 income simulation for UnlockConfig prices (M4).

Models the camp's cash per second after each purchase, from the config numbers and plot-1 distances, then buys the
level-1 list in order and prints when each pad is paid. Fits a geometric curve (ratio) from a fixed first price so
level 1 takes ~17.5 min, and flags any purchase that doesn't raise income.

Once the conveyor runs, income is the smallest of four limits: raw meat supply (butcher/stump/belt), the grill,
carrying (workers + the player) and the tables' eat rate.

    python tools/income_sim.py
"""

import math

# Config numbers (keep in sync with src/shared/Configs).
CAPACITY, PICKUP = 8, 0.12              # CarryConfig
WALK = 16                               # UnlockConfig.BaseWalkSpeed
STUMP_COOK, GRILL_COOK = 0.15, 0.4      # MachineConfig
EAT_INTERVAL, VALUE = 0.45, 5           # CustomerConfig, LevelConfig
BUTCHER_INTERVAL = 0.15                 # MachineConfig.ButcherInterval
CONVEYOR_INTERVAL = 0.15                # ConveyorConfig.Interval
WORKER_CAP, WORKER_SPEED, WORKER_PAUSE = 8, 12, 0.5   # WorkerConfig (load and unload pause each)
FLIGHT = 0.6                            # item fly-in at each pad, roughly
HUMAN = 1.25                            # a real player is ~25% slower than the ideal route
FIRST_PRICE = 100                       # ~2 laps (brief: first pad <= 90 s)
TARGET_MINUTES = 17.5

# Plot-local positions (studs).
COOP, STUMP_IN, STUMP_OUT = (-27, 15), (-12, 19), (-12, 23.5)
GRILL_IN, GRILL_OUT, STRIP = (12.2, 24), (19.7, 13.7), (19.7, -12)
WORKER_PATH = 25.6

# (type, effect) in UnlockConfig order.
ORDER = [("Capacity", 4), ("WalkSpeed", 6), ("Worker", 1), ("Butcher", 1), ("Conveyor", 1), ("Table", 1),
         ("GrillSpeed", 2), ("Worker", 1), ("Table", 1), ("Capacity", 4), ("Worker", 1), ("Next", 0)]


def dist(a, b):
    return math.hypot(a[0] - b[0], a[1] - b[1])


def route(*points):
    return sum(dist(a, b) for a, b in zip(points, points[1:]))


def income(state):
    """Cash per second with what's bought so far (the player plays the best loop available)."""
    cap = CAPACITY + state["Capacity"]
    speed = WALK + state["WalkSpeed"]
    grill = GRILL_COOK / (1 + state["GrillSpeed"])
    workers = state["Worker"]
    tables = (1 + state["Table"]) / EAT_INTERVAL
    worker_rate = workers * WORKER_CAP / (2 * WORKER_PATH / WORKER_SPEED + 2 * WORKER_PAUSE)

    if state["Butcher"] and state["Conveyor"]:
        supply = min(1 / BUTCHER_INTERVAL, 1 / STUMP_COOK, 1 / CONVEYOR_INTERVAL)
        player = cap / (HUMAN * (2 * dist(GRILL_OUT, STRIP) / speed + 2 * FLIGHT) + 1)
        return min(supply, 1 / grill, worker_rate + player, tables) * VALUE
    if state["Butcher"]:
        # The stump runs itself; the player carries raw meat to the grill and (without workers) the food on.
        carry = route(STUMP_OUT, GRILL_IN) * 2 if workers else route(STUMP_OUT, GRILL_IN, GRILL_OUT, STRIP, STUMP_OUT)
        lap = HUMAN * (carry / speed + 3 * FLIGHT) + cap * grill
        supply = min(cap / lap, 1 / BUTCHER_INTERVAL)
        return min(supply, worker_rate if workers else supply, tables) * VALUE
    # By hand: coop -> stump (chop while standing there) -> grill -> (strip, unless workers carry it) -> coop.
    path = route(COOP, STUMP_IN, STUMP_OUT, GRILL_IN, GRILL_OUT, STRIP, COOP) if not workers else route(
        COOP, STUMP_IN, STUMP_OUT, GRILL_IN, COOP)
    lap = HUMAN * (path / speed + 4 * FLIGHT) + cap * (PICKUP + STUMP_COOK) + (0 if workers else cap * grill * 0.6)
    supply = cap / lap
    return min(supply, worker_rate if workers else supply, tables) * VALUE


def simulate(prices):
    state = {"Capacity": 0, "WalkSpeed": 0, "Worker": 0, "Butcher": 0, "Conveyor": 0, "Table": 0, "GrillSpeed": 0,
             "Next": 0}
    t, cash, times = 0.0, 0.0, []
    for (kind, effect), price in zip(ORDER, prices):
        rate = income(state)
        t += max(0, price - cash) / rate
        cash = max(0, cash - price)
        times.append((kind, price, t, rate))
        state[kind] += effect
    return times


def geometric(first, ratio):
    return [int(round(first * ratio ** i, -1 if first * ratio ** i < 1000 else -2)) for i in range(len(ORDER))]


if __name__ == "__main__":
    ratio = min((abs(simulate(geometric(FIRST_PRICE, r / 100))[-1][2] / 60 - TARGET_MINUTES), r / 100)
                for r in range(110, 301))[1]
    prices = geometric(FIRST_PRICE, ratio)
    times = simulate(prices)
    print(f"first price {FIRST_PRICE}, ratio x{ratio}")
    print(f"{'#':>2} {'pad':<11} {'price':>6} {'paid at':>8} {'$/s before':>10}")
    for i, (kind, price, t, rate) in enumerate(times, 1):
        print(f"{i:>2} {kind:<11} {price:>6} {t / 60:>6.1f}m {rate:>10.2f}")
    rates = [rate for _, _, _, rate in times]
    flat = [times[i][0] for i in range(len(times) - 1) if rates[i + 1] <= rates[i] + 1e-9]
    print("purchases that don't raise income:", flat or "none")
