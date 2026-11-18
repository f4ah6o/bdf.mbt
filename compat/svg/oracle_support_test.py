import os
from pathlib import Path
import sys
import unittest
from unittest.mock import patch
sys.path.insert(0, str(Path(__file__).parent))
from oracle_support import PIN, verify_pin, pinned_source, go_environment, require_same_keys

class OracleRules(unittest.TestCase):
    def test_wrong_head_is_rejected_without_assert(self):
        with patch('subprocess.check_output', return_value='deadbeef\n'):
            with self.assertRaises(ValueError): verify_pin('/unused')
    def test_pin_reads_git_object_not_worktree(self):
        with patch('subprocess.check_output', return_value='immutable') as call:
            self.assertEqual(pinned_source('/repo', 'image/svg/value.go'), 'immutable')
            self.assertEqual(call.call_args.args[0][-1], PIN+':image/svg/value.go')
            self.assertIn('show', call.call_args.args[0])
    def test_ambient_go_options_are_disabled(self):
        with patch.dict(os.environ, {'GOFLAGS':'-overlay=bad.json','GOWORK':'bad.work'}):
            env = go_environment()
            self.assertEqual(env['GOFLAGS'], '')
            self.assertEqual(env['GOWORK'], 'off')
            self.assertEqual(env['GOPROXY'], 'off')
            self.assertEqual(env['GOENV'], 'off')
    def test_missing_extra_keys_rejected_without_assert(self):
        for a,b in [({}, {'x':None}), ({'x':None}, {})]:
            with self.assertRaises(ValueError): require_same_keys(a,b)
        require_same_keys({'x':1}, {'x':2})

if __name__ == '__main__': unittest.main()
