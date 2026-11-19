import os
import subprocess
import tempfile
from pathlib import Path
import sys
import unittest
from unittest.mock import patch
sys.path.insert(0, str(Path(__file__).parent))
from oracle_support import PIN, verify_pin, pinned_source, go_environment, require_same_keys, git_environment, materialize_pinned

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
        with patch.dict(os.environ, {'GOFLAGS':'-overlay=bad.json','GOWORK':'bad.work', 'GONOPROXY':'*', 'GOPRIVATE':'golang.org/*'}):
            env = go_environment()
            self.assertEqual(env['GOFLAGS'], '')
            self.assertEqual(env['GOWORK'], 'off')
            self.assertEqual(env['GOPROXY'], 'off')
            self.assertEqual(env['GOENV'], 'off')
            self.assertEqual(env['GONOPROXY'], 'none')
            self.assertEqual(env['GOPRIVATE'], '')
    def test_missing_extra_keys_rejected_without_assert(self):
        for a,b in [({}, {'x':None}), ({'x':None}, {})]:
            with self.assertRaises(ValueError): require_same_keys(a,b)
        require_same_keys({'x':1}, {'x':2})

class GitRules(unittest.TestCase):
    def test_git_guard_environment(self):
        with patch.dict(os.environ, {'GIT_DIR':'wrong', 'GIT_REPLACE_REF_BASE':'refs/other'}):
            env=git_environment()
            self.assertNotIn('GIT_DIR', env)
            self.assertNotIn('GIT_REPLACE_REF_BASE', env)
            self.assertEqual(env['GIT_NO_REPLACE_OBJECTS'], '1')
            self.assertEqual(env['GIT_NO_LAZY_FETCH'], '1')
            self.assertEqual(env['GIT_ALLOW_PROTOCOL'], '')
    def test_actual_replace_ref_cannot_substitute_source(self):
        with tempfile.TemporaryDirectory() as tmp:
            def git(*args, **kwargs):
                return subprocess.check_output(['git','-C',tmp,*args], **kwargs)
            git('init','-q')
            old=git('hash-object','-w','--stdin', input=b'original').decode().strip()
            replacement=git('hash-object','-w','--stdin', input=b'substituted').decode().strip()
            git('replace',old,replacement)
            self.assertEqual(git('show',old), b'substituted')
            with patch('oracle_support.PIN',old):
                # Empty path is not a tree lookup: exercise same guarded git show.
                result=git('show',old,env=git_environment())
                self.assertEqual(result,b'original')
            git('config','remote.origin.url',str(Path(tmp)/'not-a-remote'))
            denied=subprocess.run(['git','-C',tmp,'fetch','origin'], env=git_environment(),capture_output=True)
            self.assertNotEqual(denied.returncode,0)
            self.assertIn(b'transport',denied.stderr)

class TreeRules(unittest.TestCase):
    def test_actual_export_attributes_and_replace_are_ignored(self):
        with tempfile.TemporaryDirectory() as tmp, tempfile.TemporaryDirectory() as out:
            def git(*args, **kwargs): return subprocess.check_output(['git','-C',tmp,*args],**kwargs)
            git('init','-q')
            Path(tmp,'keep.go').write_text('original')
            git('add','keep.go')
            tree=git('write-tree').decode().strip()
            oid=git('rev-parse',tree+':keep.go').decode().strip()
            alternate=git('hash-object','-w','--stdin',input=b'substituted').decode().strip()
            git('replace',oid,alternate)
            Path(tmp,'.git/info/attributes').write_text('keep.go export-ignore\n')
            with patch('oracle_support.PIN',tree): materialize_pinned(tmp,out)
            self.assertEqual(Path(out,'keep.go').read_text(),'original')
    def test_nonregular_and_escape_tree_entries_rejected(self):
        for entry in [b'120000 blob 123\tlink\0', b'100644 blob 123\t../escape\0']:
            with tempfile.TemporaryDirectory() as out, patch('subprocess.check_output', return_value=entry):
                with self.assertRaises(ValueError): materialize_pinned('/repo',out)

if __name__ == '__main__': unittest.main()
