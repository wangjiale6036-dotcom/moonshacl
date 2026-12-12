import fs from 'node:fs';
import path from 'node:path';
const executable = process.platform==='win32'?'moon.exe':'moon';
const local = path.resolve(process.env.MOON_HOME ||
  ['.tools/moon-rc2','.tools/moon-rc1'].find(dir=>fs.existsSync(path.join(dir,'bin',executable))) || '.tools/moon-rc2');
const binary = path.join(local,'bin',executable);
if (process.env.MOON_HOME && !fs.existsSync(binary)) throw new Error(`No MoonBit executable under MOON_HOME: ${local}`);
export const moon = fs.existsSync(binary) ? binary : 'moon';
export const moonEnv = fs.existsSync(binary) ? {...process.env,MOON_HOME:local} : process.env;
