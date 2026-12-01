import unittest
from world_sim import Town, NPC, demo

class TestTown(unittest.TestCase):
    def test_determinism(self):
        a,b=demo(),demo()
        a.advance(48); b.advance(48)
        self.assertEqual(a.snapshot(), b.snapshot())
    def test_restore(self):
        a=demo()
        a.advance(12)
        b=Town.restore(a.snapshot())
        a.advance(36); b.advance(36)
        self.assertEqual(a.snapshot(), b.snapshot())
    def test_nonnegative_stock(self):
        a=demo(1000)
        a.advance(168)
        self.assertTrue(all(v>=0 for v in a.stock.values()))
        self.assertTrue(all(0<=n.hunger<=100 and 0<=n.fatigue<=100 for n in a.npcs))
        self.assertLessEqual(len(a.events),512)
    def test_smith_requires_wood(self):
        a=Town(minute=8*60, stock={"food":0,"wood":0,"tools":0,"coins":0,"security":0}, npcs=[NPC("s","smith")])
        a.step()
        self.assertEqual(a.stock["tools"],0)
        self.assertEqual(a.npcs[0].activity,"await_supplies")
    def test_unique_ids(self):
        with self.assertRaises(ValueError):
            Town(npcs=[NPC("x","guard"),NPC("x","farmer")])
    def test_limit(self):
        with self.assertRaises(ValueError):
            demo().advance(169)
    def test_day_night(self):
        a=Town(npcs=[NPC("x","farmer")])
        a.step(); self.assertEqual(a.npcs[0].activity,"sleep")
        a.minute=8*60; a.step(); self.assertEqual(a.npcs[0].activity,"work")
        self.assertGreater(a.stock["food"],100)

if __name__=="__main__":
    unittest.main()
