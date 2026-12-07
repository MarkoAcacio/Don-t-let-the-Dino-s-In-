"""Level-1 income simulation for UnlockConfig prices (M4).

Models the camp's cash per second after each purchase, from the real config numbers and plot-1 distances, then
buys the level-1 list in order and prints when each pad is paid. Picks the geometric curve (first price, ratio)
that best hits the GDD pace: first pad <= 90 s, first worker ~5 min, buy-out 15-20 min.

    python tools/income_sim.py
"""

import math

# Config numbers (keep in sync with src/shared/Configs).
CAPACITY, PICKUP = 8, 0.12              # CarryConfig
WALK = 16                               # UnlockConfig.BaseWalkSpeed
STUMP_COOK, GRILL_COOK = 0.25, 0.4      # MachineConfig
EAT_INTERVAL, VALUE = 0.45, 5           # CustomerConfig, LevelConfig
BUTCHER_INTERVAL = 0.3                  # MachineConfig.ButcherInterval
CONVEYOR_INTERVAL = 0.3                 # ConveyorConfig.Interval
WORKER_CAP, WORKER_SPEED, WORKER_PAUSE = 8, 12, 0.5   # WorkerConfig (load and unload pause each)
FLIGHT = 0.6                            # item fly-in at each pad, roughly
HUMAN = 1.25                            # a real player is ~25% slower than the ideal route

# Plot-local positions (studs).
COOP, STUMP_IN, STUMP_OUT = (-27, 15), (-12, 19.5), (-12, 24)
GRILL_IN, GRILL_OUT, STRIP = (12.2, 24), (19.7, 13.7), (19.7, -12)
WORKER_PATH = 25.7


def dist(a, b):
    return math.hypot(a[0] - b[0], a[1] - b[1])


def route(*points):
    return sum(dist(a, b) for a, b in zip(points, points[1:]))


ORDER = ["Capacity", "WalkSpeed", "Worker", "Butcher", "Conveyor", "GrillSpeed", "Worker", "Capacity", "Worker", "Next"]


def income(state):
    """Cash per second with what's bought so far (the player plays the best loop available)."""
    cap = CAPACITY + 4 * state["Capacity"]
    speed = WALK + 6 * state["WalkSpeed"]
    grill = GRILL_COOK / (1 + state["GrillSpeed"])
    workers = state["Worker"]
    table = 1 / EAT_INTERVAL
    worker_rate = workers * WORKER_CAP / (2 * WORKER_PATH / WORKER_SPEED + 2 * WORKER_PAUSE)

    if state["Butcher"] and state["Conveyor"]:
        # Butcher + belt feed the grill; the player carries grill output -> strip alongside the workers.
        supply = min(1 / BUTCHER_INTERVAL, 1 / STUMP_COOK, 1 / CONVEYOR_INTERVAL, 1 / grill)
        player = cap / (HUMAN * (2 * dist(GRILL_OUT, STRIP) / speed + 2 * FLIGHT) + cap * grill * 0.3)
        return min(supply, worker_rate + player, table) * VALUE
    if state["Butcher"]:
        # The stump runs itself; the player carries raw meat to the grill and (without workers) the food on.
        carry = route(STUMP_OUT, GRILL_IN) * 2 if workers else route(STUMP_OUT, GRILL_IN, GRILL_OUT, STRIP, STUMP_OUT)
        lap = HUMAN * (carry / speed + 3 * FLIGHT) + cap * grill
        supply = min(cap / lap, 1 / BUTCHER_INTERVAL)
        return min(supply, worker_rate if workers else supply, table) * VALUE
    # By hand: coop -> stump (chop while standing there) -> grill -> (strip, unless workers carry it) -> coop.
    path = route(COOP, STUMP_IN, STUMP_OUT, GRILL_IN, GRILL_OUT, STRIP, COOP) if not workers else route(
        COOP, STUMP_IN, STUMP_OUT, GRILL_IN, COOP)
    lap = HUMAN * (path / speed + 4 * FLIGHT) + cap * (PICKUP + STUMP_COOK) + (0 if workers else cap * grill * 0.6)
    supply = cap / lap
    return min(supply, worker_rate if workers else supply, table) * VALUE


def simulate(prices):
    state = {k: 0 for k in set(ORDER)}
    t, cash, times = 0.0, 0.0, []
    for kind, price in zip(ORDER, prices):
        rate = income(state)
        t += max(0, price - cash) / rate
        cash = max(0, cash - price)
        times.append((kind, price, t, rate))
        state[kind] += 1
    return times


def geometric(first, ratio):
    return [int(round(first * ratio ** i, -1 if first * ratio ** i < 1000 else -2)) or 5 for i in range(len(ORDER))]


def score(times):
    first_pad, worker1, total = times[0][2], times[2][2], times[-1][2]
    return (max(0, first_pad - 90) + abs(worker1 - 300) + max(0, 900 - total) + max(0, total - 1200)
            + abs(total - 1050) * 0.2)


if __name__ == "__main__":
    best = min(((score(simulate(geometric(f, r / 100))), f, r / 100)
                for f in range(40, 201, 5) for r in range(130, 281, 5)), key=lambda x: x[0])
    _, first, ratio = best
    prices = geometric(first, ratio)
    print(f"first price {first}, ratio x{ratio}")
    print(f"{'#':>2} {'pad':<11} {'price':>6} {'paid at':>8} {'$/s before':>10}")
    for i, (kind, price, t, rate) in enumerate(simulate(prices), 1):
        print(f"{i:>2} {kind:<11} {price:>6} {t / 60:>6.1f}m {rate:>10.2f}")
