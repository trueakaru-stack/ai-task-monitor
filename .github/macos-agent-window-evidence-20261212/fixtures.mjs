import fs from 'node:fs';
import path from 'node:path';

// Synthetic fixtures for a disposable, profile-denying macOS runner only.
const env = process.env;
if (env.GITHUB_ACTIONS !== 'true' || env.RUNNER_ENVIRONMENT !== 'github-hosted' ||
    env.RUNNER_OS !== 'macOS' || env.AITM_MACOS_TEST_SANDBOX !== '1' ||
    env.AITM_SYNTHETIC_REQUIRED !== '1' || !env.AITM_SYNTHETIC_TEST_ROOT || !env.AITM_CI_DENIED_FILE) {
  throw new Error('Synthetic fixtures require the isolated hosted Mac sandbox');
}
try {
  fs.readFileSync(env.AITM_CI_DENIED_FILE);
  throw new Error('The runner-profile read guard is not active');
} catch (error) {
  if (error.code !== 'EACCES' && error.code !== 'EPERM') throw error;
}
const temp = path.resolve(env.AITM_SYNTHETIC_TEST_ROOT);
if (temp !== fs.realpathSync(temp) || !/^\/Users\/runner\/work\/_temp\/aitm-card-tests\.[^/]+\/temp$/.test(temp)) {
  throw new Error('Unexpected synthetic temporary root');
}
const root = path.resolve(process.argv[3] ?? '');
if (path.dirname(root) !== temp || !/^aitm-live-app\.[A-Za-z0-9]+$/.test(path.basename(root)) ||
    root !== fs.realpathSync(root) || !fs.lstatSync(root).isDirectory() || fs.lstatSync(root).isSymbolicLink()) {
  throw new Error('Unexpected application fixture root');
}
const codex = path.join(root, 'codex');
const sessions = path.join(codex, 'sessions');
const support = path.join(root, 'support');
const home = path.join(root, 'home');
const index = path.join(codex, 'session_index.jsonl');
const manifest = path.join(root, 'fixture-paths.json');
const names = ['Atlas', 'Boreal', 'Cedar', 'Curie', 'Dirac', 'Emmy', 'Gauss', 'Noether', 'Pascal', 'Raman', 'Sophie', 'Turing'];
const ids = ['019127f4-35ae-7c73-9e72-a10123456789', ...names.map((_, i) => `019127f4-35ae-7c73-9e72-a1012345${String(i + 1).padStart(4, '0')}`)];
const language = process.argv[4];
if (!['ru', 'en'].includes(language)) throw new Error('Expected ru or en fixture language');
const titles = [language === 'ru' ? 'Проверка загрузки событий' : 'Review event loading', ...names];
const activities = language === 'ru' ? ['Проверяю обработку событий', ...names.map(() => 'Проверяю исходные данные')]
  : ['Checking event processing', ...names.map(() => 'Checking input data')];
const steps = language === 'ru' ? ['Изучить источник событий', 'Проверить загрузку данных',
  'Проверить обработку событий', 'Сравнить результаты']
  : ['Inspect the event source', 'Check data loading', 'Check event processing', 'Compare results'];
const now = () => new Date().toISOString();
const line = value => `${JSON.stringify(value)}\n`;

function writeNew(file, contents) {
  fs.writeFileSync(file, contents, { encoding: 'utf8', flag: 'wx', mode: 0o600 });
}
function addActivity(file, number) {
  const stat = fs.lstatSync(file);
  if (!stat.isFile() || stat.isSymbolicLink() || stat.nlink !== 1 ||
      fs.realpathSync(file) !== file) throw new Error('Unexpected rollout file');
  const fd = fs.openSync(file, fs.constants.O_WRONLY | fs.constants.O_APPEND | fs.constants.O_NOFOLLOW);
  try {
    fs.writeSync(fd, line({ timestamp: now(), type: 'event_msg', payload: {
      type: 'agent_reasoning', turn_id: `turn-${number}`, text: `**${activities[number]}**`
    }}));
  } finally { fs.closeSync(fd); }
}

if (process.argv[2] === 'create') {
  for (const directory of [codex, sessions, support, home]) fs.mkdirSync(directory, { mode: 0o700 });
  const [year, month, day] = now().slice(0, 10).split('-');
  const yearDirectory = path.join(sessions, year);
  const monthDirectory = path.join(yearDirectory, month);
  const dayDirectory = path.join(monthDirectory, day);
  for (const directory of [yearDirectory, monthDirectory, dayDirectory]) fs.mkdirSync(directory, { mode: 0o700 });
  const rolloutFiles = ids.map(id => path.join(dayDirectory, `rollout-${year}-${month}-${day}T15-31-00-${id}.jsonl`));
  writeNew(manifest, JSON.stringify({ language, rolloutFiles }));
  writeNew(index, ids.map((id, i) => line({ id, thread_name: titles[i] })).join(''));
  ids.forEach((id, i) => {
    const agentPath = `/root/helper_${String(i).padStart(2, '0')}`;
    const agentName = names[i - 1];
    const metadata = i === 0 ? { id, source: 'exec', thread_source: 'user' } : {
      id, thread_source: 'subagent', parent_thread_id: ids[0], agent_path: agentPath, agent_nickname: agentName,
      source: { subagent: { thread_spawn: { parent_thread_id: ids[0], agent_path: agentPath, agent_nickname: agentName } } }
    };
    const rows = [
      { timestamp: now(), type: 'session_meta', payload: metadata },
      { timestamp: now(), type: 'event_msg', payload: { type: 'task_started', turn_id: `turn-${i}` } }
    ];
    if (i === 0) rows.push({ timestamp: now(), type: 'response_item', payload: {
      type: 'function_call', name: 'update_plan', turn_id: `turn-${i}`,
      arguments: JSON.stringify({ plan: [
        { step: steps[0], status: 'completed' },
        { step: steps[1], status: 'completed' },
        { step: steps[2], status: 'completed' },
        { step: steps[3], status: 'pending' }
      ] })
    }});
    writeNew(rolloutFiles[i], rows.map(line).join(''));
  });
} else if (process.argv[2] === 'activate') {
  const values = fs.lstatSync(manifest);
  if (!values.isFile() || values.isSymbolicLink() || values.nlink !== 1 || fs.realpathSync(manifest) !== manifest) {
    throw new Error('Unexpected fixture manifest');
  }
  const stored = JSON.parse(fs.readFileSync(manifest, 'utf8'));
  const rolloutFiles = stored.rolloutFiles;
  if (stored.language !== language || !Array.isArray(rolloutFiles) || rolloutFiles.length !== ids.length) {
    throw new Error('Invalid fixture manifest');
  }
  rolloutFiles.forEach((file, i) => {
    const relative = path.relative(sessions, file);
    if (!/^\d{4}\/\d{2}\/\d{2}\/rollout-\d{4}-\d{2}-\d{2}T15-31-00-[0-9a-f-]+\.jsonl$/.test(relative) ||
        !relative.endsWith(`${ids[i]}.jsonl`)) throw new Error('Unexpected rollout path');
    addActivity(file, i);
  });
} else {
  throw new Error('Expected create or activate');
}
