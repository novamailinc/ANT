'use strict';
/* Mainnet gate state for ANT Desktop.
   Mainnet is the product network. Activation awaits final authorization, a separate step
   that needs a tagged mainnet build, a runtime acknowledgement, and a
   named operator window, plus the custody and policy decisions below.
   This module only reports gate state. It never enables mainnet. */
(function (root, factory) {
  const api = factory();
  if (typeof module === 'object' && module.exports) module.exports = api;
  else root.AntMainnet = api;
})(typeof self !== 'undefined' ? self : this, function () {
  const FIRST_TEST_CAP_BTC = '0.001';

  function text(v) { return String(v === undefined || v === null ? '' : v).trim(); }

  /* settings carries operator decisions. system carries facts the
     operator cannot self certify in the interface, such as whether
     this binary is a tagged mainnet build. */
  function evaluateMainnetGate(settings, system) {
    const s = settings || {};
    const sys = system || {};
    const items = [
      {
        id: 'taggedBuild',
        title: 'Tagged mainnet build',
        body: 'Activation needs the separate tagged mainnet build. This desktop build is not that build.',
        done: sys.taggedMainnetBuild === true,
        kind: 'system'
      },
      {
        id: 'runtimeAck',
        title: 'Runtime acknowledgement',
        body: 'The operator must acknowledge mainnet activation at runtime in the tagged build.',
        done: sys.runtimeAcknowledgement === true,
        kind: 'system'
      },
      {
        id: 'window',
        title: 'Named mainnet window',
        body: 'Start, stop, duration and stop conditions named by the operator before any real funds move.',
        done: text(s.mainnetWindow).length > 0,
        detail: text(s.mainnetWindow),
        kind: 'operator'
      },
      {
        id: 'freshIdentity',
        title: 'Fresh mainnet identities',
        body: 'New identities created for mainnet, with seed words held on paper by the operator.',
        done: s.freshMainnetIdentity === true,
        kind: 'operator'
      },
      {
        id: 'seedPaper',
        title: 'Seed paper verification',
        body: 'Seed copied to paper, verified offline, and any seed file deleted from the operator machine.',
        done: s.seedPaperVerified === true,
        kind: 'operator'
      },
      {
        id: 'feePolicy',
        title: 'Fee policy decision',
        body: 'How channel, routing and onchain fees are set and capped during the window.',
        done: text(s.feePolicy).length > 0,
        detail: text(s.feePolicy),
        kind: 'operator'
      },
      {
        id: 'peerDiscovery',
        title: 'Peer discovery decision',
        body: 'Known operators only, or a public discovery path, decided before activation.',
        done: text(s.peerDiscovery).length > 0,
        detail: text(s.peerDiscovery),
        kind: 'operator'
      },
      {
        id: 'watchtower',
        title: 'Watchtower ready',
        body: 'A trusted watchtower registered so a cheating peer is punished while offline.',
        done: s.watchtowerReady === true,
        kind: 'operator'
      },
      {
        id: 'channelBackup',
        title: 'Channel backup ready',
        body: 'Static channel backup exported and stored offline with the paper record.',
        done: s.channelBackupReady === true,
        kind: 'operator'
      },
      {
        id: 'audit',
        title: 'Independent audit or waiver',
        body: 'Independent audit completed, or an explicit waiver with the risk accepted by the operator.',
        done: text(s.auditDecision) === 'audit complete' || text(s.auditDecision) === 'waiver accepted',
        detail: text(s.auditDecision),
        kind: 'operator'
      }
    ];
    const doneCount = items.filter((i) => i.done).length;
    return {
      productNetwork: 'mainnet',
      capBtc: text(s.mainnetCapBtc) || FIRST_TEST_CAP_BTC,
      items,
      doneCount,
      totalCount: items.length,
      /* Ready only when every gate, system and operator, is satisfied.
         The interface can never flip the system gates by itself. */
      activationReady: doneCount === items.length,
      activationState: doneCount === items.length ? 'READY FOR OPERATOR ACTIVATION' : 'AWAITING AUTHORIZATION'
    };
  }

  return { FIRST_TEST_CAP_BTC, evaluateMainnetGate };
});
