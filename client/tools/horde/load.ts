// Node 工具和测试用：从 assets/resources/config/horde/*.json 读规则表
import { readFileSync } from 'node:fs';
import { join } from 'node:path';
import { HORDE_CONFIG_FILES, makeHordeConfig, type HordeConfig } from '../../assets/scripts/core/horde/config';

export const CLIENT_DIR = join(__dirname, '..', '..');
export const CONFIG_DIR = join(CLIENT_DIR, 'assets', 'resources', 'config', 'horde');

export function readConfigFiles(dir = CONFIG_DIR): Record<string, unknown> {
  const files: Record<string, unknown> = {};
  for (const f of HORDE_CONFIG_FILES) files[f] = JSON.parse(readFileSync(join(dir, f + '.json'), 'utf8'));
  return files;
}

export function loadHordeConfig(dir = CONFIG_DIR): HordeConfig { return makeHordeConfig(readConfigFiles(dir)); }
