'use strict';
/* Exact BTC denomination tests. No floating point anywhere. */
const assert = require('assert');
const money = require('../src/money');
const { evaluateMainnetGate } = require('../src/mainnet');

let passed = 0;
function eq(actual, expected, label) {
  assert.strictEqual(actual, expected, label + ': expected ' + expected + ', got ' + actual);
  passed += 1;
  console.log('PASS', label, '=', actual);
}
function throws(fn, label) {
  assert.throws(fn, undefined, label);
  passed += 1;
  console.log('PASS', label, 'rejected');
}

/* The first mainnet test cap, exactly. */
eq(money.parseBtcToSats('0.001'), 100000n, 'cap 0.001 BTC in sats');
eq(money.satsToBtc(100000), '0.001', 'cap sats back to BTC');
eq(money.satsToBtcFixed(100000), '0.00100000', 'cap fixed form');
eq(money.formatBtc(100000), '0.001 BTC', 'cap display');
eq(money.parseBtcToSats('0.00100000'), 100000n, 'cap eight decimal input');

/* Smallest and whole units. */
eq(money.parseBtcToSats('0.00000001'), 1n, 'one satoshi');
eq(money.satsToBtc(1), '0.00000001', 'one satoshi display');
eq(money.parseBtcToSats('1'), 100000000n, 'one BTC');
eq(money.satsToBtc(100000000), '1', 'one BTC display');
eq(money.parseBtcToSats('0'), 0n, 'zero');
eq(money.satsToBtc(0), '0', 'zero display');
eq(money.parseBtcToSats('.5'), 50000000n, 'leading dot input');

/* Live proof balances from the regtest backend, exact. */
eq(money.satsToBtc(4946530), '0.0494653', 'local channel balance');
eq(money.satsToBtc(5050000), '0.0505', 'remote channel balance');
eq(money.satsToBtc(10000000), '0.1', 'channel capacity');
eq(money.satsToBtc(200000000), '2', 'wallet funding');
eq(money.satsToBtc(-50000), '-0.0005', 'negative activity amount');
eq(money.formatSats(4946530), '4,946,530 sats', 'secondary sats detail');

/* Channel cap and large values stay exact through BigInt. */
eq(money.parseBtcToSats('100'), 10000000000n, '100 BTC channel cap');
eq(money.satsToBtc(10000000000n), '100', '100 BTC display');
eq(money.parseBtcToSats('21000000'), 2100000000000000n, 'full supply');
eq(money.satsToBtc('2100000000000000'), '21000000', 'full supply display');
eq(money.parseBtcToSatsNumber('0.1'), 10000000, 'channel input as number');
eq(money.parseBtcToSatsNumber('0.000001'), 100, 'fee limit input as number');

/* Round trips never drift. */
for (const sats of [1, 7, 100, 999, 100000, 123456789, 4946530, 10000000, 9999999999]) {
  eq(money.parseBtcToSats(money.satsToBtc(sats)), BigInt(sats), 'round trip ' + sats);
}

/* Bad input is refused, never rounded or guessed. */
throws(() => money.parseBtcToSats('0.000000001'), 'nine decimal places');
throws(() => money.parseBtcToSats('1e-3'), 'exponent notation');
throws(() => money.parseBtcToSats('1,000'), 'comma grouping');
throws(() => money.parseBtcToSats('-0.001'), 'negative by default');
throws(() => money.parseBtcToSats(''), 'empty input');
throws(() => money.parseBtcToSats('abc'), 'letters');
throws(() => money.parseBtcToSats('0.001 BTC'), 'unit suffix');
eq(money.parseBtcToSats('-0.0005', { allowNegative: true }), -50000n, 'negative when allowed');

/* Mainnet gate honesty. Operator decisions alone never activate. */
const decided = {
  mainnetWindow: 'Named window with stop conditions',
  freshMainnetIdentity: true,
  seedPaperVerified: true,
  feePolicy: 'Capped fees',
  peerDiscovery: 'Known operators only',
  watchtowerReady: true,
  channelBackupReady: true,
  auditDecision: 'waiver accepted',
  mainnetCapBtc: '0.001'
};
let gate = evaluateMainnetGate(decided, {});
eq(gate.productNetwork, 'mainnet', 'product network is mainnet');
eq(gate.activationState, 'AWAITING AUTHORIZATION', 'activation awaiting authorization');
eq(gate.capBtc, '0.001', 'gate cap');
eq(gate.activationReady, false, 'operator decisions alone cannot activate');
eq(gate.doneCount, 8, 'operator items done, system gates pending');
gate = evaluateMainnetGate(decided, { taggedMainnetBuild: true, runtimeAcknowledgement: true });
eq(gate.activationReady, true, 'all gates satisfied');
gate = evaluateMainnetGate({}, {});
eq(gate.doneCount, 0, 'fresh install has no gates done');
eq(gate.activationReady, false, 'fresh install not ready');

console.log('ALL MONEY AND GATE TESTS PASS', passed, 'assertions');
