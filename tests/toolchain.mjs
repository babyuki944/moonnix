// Gate on the compiler. The moon package manager has its own version series.
import { execFileSync } from 'node:child_process'
import assert from 'node:assert/strict'

function supported(version) {
  const match = /^v?(\d+)\.(\d+)\.(\d+)(?:-rc(\d+))?(?:\+[\w.-]+)?$/.exec(version)
  if (!match) return false
  const [, major, minor, patch, rc] = match
  if (Number(major) !== 1) return Number(major) > 1
  return Number(minor) > 0 || Number(patch) > 0 || rc === undefined || Number(rc) >= 3
}

for (const version of ['v0.1.20261218', '1.0.0-rc2+ca74ebe6d', '1.0.0-beta', 'unknown']) {
  assert.equal(supported(version), false, version)
}
for (const version of ['v1.0.0-rc3+59b6157b9', '1.0.0-rc10', '1.0.0', '1.1.0', '2.0.0']) {
  assert.equal(supported(version), true, version)
}

const version = execFileSync('moonc', ['-v'], { encoding: 'utf8' }).trim().split(/\s+/)[0]
if (!supported(version)) {
  console.error('MoonNix needs moonc >= 1.0.0-rc3. Detected ' + version + '.')
  process.exitCode = 1
} else {
  console.log('Compiler check passed: moonc ' + version)
}
