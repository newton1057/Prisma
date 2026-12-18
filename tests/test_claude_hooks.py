import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys
import tempfile
import unittest


ROOT = Path(__file__).resolve().parents[1]
HOOK = ROOT / 'plugin' / 'scripts' / 'on_stop.sh'


@unittest.skipUnless(sys.platform == 'darwin' and shutil.which('jq'), 'macOS hook scripts; jq is required')
class ClaudeHookTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        home = Path(self.temp.name)
        support = home / 'Library' / 'Application Support' / 'Prisma'
        support.mkdir(parents=True)
        (support / 'runtime.json').write_text(json.dumps({'port': 8787, 'token': 'test-token'}))
        bin_dir = home / 'bin'
        bin_dir.mkdir()
        curl = bin_dir / 'curl'
        curl.write_text('''#!/bin/bash
while [ "$#" -gt 0 ]; do
  if [ "$1" = "--data-binary" ]; then
    printf '%s\\n' "$2" | jq -c . >> "$PRISMA_TEST_PAYLOADS"
    exit 0
  fi
  shift
done
printf '%s' '{"app":"Prisma"}'
''')
        curl.chmod(0o755)
        self.payloads = home / 'payloads.jsonl'
        self.env = dict(os.environ, HOME=str(home), PATH=str(bin_dir) + os.pathsep + os.environ['PATH'],
                        PRISMA_TEST_PAYLOADS=str(self.payloads),
                        CLAUDE_CODE_DESKTOP_APP_VERSION='', CLAUDE_CODE_ENTRYPOINT='')

    def run_hook(self, event, env=None):
        result = subprocess.run(['bash', str(HOOK)], input=json.dumps(event), text=True,
                                capture_output=True, env=env or self.env, check=True)
        self.assertEqual(json.loads(result.stdout), {})

    def messages(self):
        if not self.payloads.exists():
            return []
        return [json.loads(line) for line in self.payloads.read_text().splitlines()]

    def test_claude_question_is_registered_and_announced_once(self):
        config = json.loads((ROOT / 'plugin' / 'hooks' / 'hooks.json').read_text())['hooks']
        self.assertTrue(any(re.fullmatch(entry['matcher'], 'AskUserQuestion')
                            for entry in config['PreToolUse']))
        self.assertIn('PermissionRequest', config)
        event = {'hook_event_name': 'PreToolUse', 'tool_name': 'AskUserQuestion',
                 'session_id': 'claude-session', 'tool_input': {'questions': [
                     {'question': '¿Qué prefieres?', 'options': [
                         {'label': 'Primera'}, {'label': 'Segunda (Recommended)'}]}]}}
        self.run_hook(event)
        self.run_hook(dict(event, hook_event_name='PermissionRequest'))
        messages = self.messages()
        self.assertEqual(len(messages), 1)
        self.assertEqual(messages[0]['text'], '¿Qué prefieres? Opciones: Primera, Segunda.')
        self.assertEqual(messages[0]['source'], 'claude-code')

    def test_claude_reply_reaches_the_orb_of_its_window(self):
        transcript = Path(self.temp.name) / 'claude.jsonl'
        line = {'type': 'assistant', 'message': {'role': 'assistant', 'content': [
            {'type': 'text', 'text': 'Hecho.\n\n<ForPrisma>\nListo, terminé.\n</ForPrisma>'}]}}
        transcript.write_text(json.dumps(line, separators=(',', ':')) + '\n')
        self.run_hook({'hook_event_name': 'Stop', 'session_id': 'claude-session',
                       'transcript_path': str(transcript)})
        message = self.messages()[0]
        self.assertEqual(message['text'], 'Listo, terminé.')
        self.assertEqual(message['source'], 'claude-code')
        self.assertIsInstance(message['pid'], int)

    def test_claude_desktop_replies_are_told_apart(self):
        transcript = Path(self.temp.name) / 'claude.jsonl'
        line = {'type': 'assistant', 'message': {'role': 'assistant', 'content': [
            {'type': 'text', 'text': 'Hecho.\n\n<ForPrisma>\nListo, terminé.\n</ForPrisma>'}]}}
        transcript.write_text(json.dumps(line, separators=(',', ':')) + '\n')
        env = dict(self.env, CLAUDE_CODE_DESKTOP_APP_VERSION='19.9903.1')
        self.run_hook({'hook_event_name': 'Stop', 'session_id': 'desktop-session',
                       'transcript_path': str(transcript)}, env=env)
        message = self.messages()[0]
        self.assertEqual(message['text'], 'Listo, terminé.')
        self.assertEqual(message['source'], 'claude-desktop')
        self.assertIsInstance(message['pid'], int)
        # The desktop app's own question cards are announced the same way.
        self.run_hook({'hook_event_name': 'PreToolUse', 'tool_name': 'AskUserQuestion',
                       'session_id': 'desktop-session', 'tool_input': {'questions': [
                           {'question': '¿Seguimos?', 'options': [{'label': 'Sí'}, {'label': 'No'}]}]}}, env=env)
        self.assertEqual(self.messages()[1]['source'], 'claude-desktop')
        self.assertEqual(self.messages()[1]['text'], '¿Seguimos? Opciones: Sí, No.')

    def test_claude_permission_and_unrelated_tool(self):
        self.run_hook({'hook_event_name': 'PreToolUse', 'tool_name': 'Read'})
        self.assertEqual(self.messages(), [])
        self.run_hook({'hook_event_name': 'PermissionRequest', 'tool_name': 'Bash',
                       'session_id': 'claude-session', 'tool_input': {}})
        self.assertEqual(self.messages()[0]['text'], '¿Me permites ejecutar este comando en la terminal?')

    def test_large_codex_transcript_is_not_misclassified_as_claude(self):
        transcript = Path(self.temp.name) / 'rollout-large.jsonl'
        huge_padding = 'x' * 120_000
        transcript.write_text(
            f'{{"type":"session_meta","padding":"{huge_padding}"}}\n'
            + (f'{{"type":"model","padding":"{huge_padding}"}}\n' * 4)
        )
        self.run_hook({
            'hook_event_name': 'Stop',
            'session_id': '01a1b6a2-9b01-7c02-8de1-98b9f34061c9',
            'transcript_path': str(transcript),
            'last_assistant_message': 'Listo.\n\n<ForPrisma>\nTodo quedó corregido.\n</ForPrisma>',
        })
        message = self.messages()[0]
        self.assertEqual(message['source'], 'codex')
        self.assertEqual(message['text'], 'Todo quedó corregido.')
        self.assertNotIn('pid', message)


if __name__ == '__main__':
    unittest.main()
