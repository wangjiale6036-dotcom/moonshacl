import fs from 'node:fs';
import path from 'node:path';
const local = path.resolve(process.env.MOON_HOME || '.tools/moon-rc1');
const binary = path.join(local,'bin',process.platform==='win32'?'moon.exe':'moon');
if (process.env.MOON_HOME && !fs.existsSync(binary)) throw new Error(`No MoonBit executable under MOON_HOME: ${local}`);
export const moon = fs.existsSync(binary) ? binary : 'moon';
export const moonEnv = fs.existsSync(binary) ? {...process.env,MOON_HOME:local} : process.env;
