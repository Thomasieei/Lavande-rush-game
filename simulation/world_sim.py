"""ETERNAL deterministic offline NPC simulation prototype, standard library only."""
from dataclasses import dataclass, field, asdict
import json
import pathlib

# Source unique partagée avec Godot (GameData, table npc_roles).
_ROLES_FILE = pathlib.Path(__file__).resolve().parent.parent / "data" / "npc_roles.json"
ROLES = {r["id"]: (r["produces"], r["quantity"])
         for r in json.loads(_ROLES_FILE.read_text(encoding="utf-8"))}

@dataclass
class NPC:
    id: str
    role: str
    hunger: int = 0
    fatigue: int = 0
    activity: str = "idle"
    coins: int = 0
    reputation: int = 0
    last_location: str = "home"

@dataclass
class Town:
    minute: int = 0
    stock: dict = field(default_factory=lambda: {"food": 100, "wood": 25, "tools": 0, "coins": 0, "security": 0})
    npcs: list = field(default_factory=list)
    events: list = field(default_factory=list)
    def __post_init__(self):
        if len({n.id for n in self.npcs}) != len(self.npcs):
            raise ValueError("NPC identifiers must be unique")
        if any(n.role not in ROLES for n in self.npcs):
            raise ValueError("Unknown occupation")
    def event(self, npc, kind):
        self.events.append({"minute": self.minute, "npc": npc.id, "kind": kind})
        if len(self.events) > 512:
            del self.events[:-512]
    def step(self):
        # One logical hour: no pathfinding, skeleton, or LLM for absent NPCs.
        hour = (self.minute // 60) % 24
        for n in sorted(self.npcs, key=lambda x: x.id):
            previous = n.activity
            n.hunger = min(100, n.hunger + 6)
            if n.hunger >= 36 and self.stock["food"] > 0:
                self.stock["food"] -= 1
                n.hunger = max(0, n.hunger - 32)
                n.activity, n.last_location = "eat", "home"
            elif hour < 6 or hour >= 22 or n.fatigue >= 80:
                n.fatigue = max(0, n.fatigue - 20)
                n.activity, n.last_location = "sleep", "home"
            elif 7 <= hour < 18 and n.hunger < 85:
                n.activity, n.last_location = "work", "work:" + n.role
                n.fatigue = min(100, n.fatigue + 8)
                resource, quantity = ROLES[n.role]
                # Smith requires wood, preventing production from nothing.
                if n.role == "smith":
                    if self.stock["wood"] <= 0:
                        n.activity = "await_supplies"
                    else:
                        self.stock["wood"] -= 1
                        self.stock[resource] += quantity
                        n.coins += 1
                else:
                    self.stock[resource] += quantity
                    n.coins += 1
            else:
                n.activity, n.last_location = "socialize", "plaza"
                n.fatigue = max(0, n.fatigue - 4)
            if n.activity != previous:
                self.event(n, n.activity)
        self.minute += 60
    def advance(self, hours):
        if not isinstance(hours, int) or not 0 <= hours <= 168:
            raise ValueError("advance accepts 0..168 whole hours per call")
        for _ in range(hours):
            self.step()
    def snapshot(self):
        return json.dumps(asdict(self), sort_keys=True, separators=(",", ":"))
    @classmethod
    def restore(cls, snapshot):
        d = json.loads(snapshot)
        d["npcs"] = [NPC(**n) for n in d["npcs"]]
        return cls(**d)

def demo(count=100):
    roles = tuple(ROLES)
    return Town(npcs=[NPC(str(i), roles[i % len(roles)]) for i in range(count)])

if __name__ == "__main__":
    town = demo()
    town.advance(24)
    print(json.dumps({"minute": town.minute, "population": len(town.npcs), "stock": town.stock, "events": len(town.events)}, indent=2))
