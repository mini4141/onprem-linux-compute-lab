import unittest

from inventory_parser import parse


class ParseTest(unittest.TestCase):
    def test_groups_and_hosts(self):
        text = "[controller]\nnode1\n\n[compute]\nnode2 ansible_host=x  # comment\nnode3\n"
        self.assertEqual(parse(text), {"controller": ["node1"], "compute": ["node2", "node3"]})


if __name__ == "__main__":
    unittest.main()
