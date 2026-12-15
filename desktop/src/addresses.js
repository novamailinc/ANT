'use strict';
/* Address book for one wallet. Many Bitcoin addresses, one seed.
   Labels and creation times live in a local file next to settings. */
const fs = require('fs');
const path = require('path');

function addressFile(settingsFile) {
  return path.join(path.dirname(settingsFile), 'addresses.json');
}
function loadAddresses(settingsFile) {
  try {
    const data = JSON.parse(fs.readFileSync(addressFile(settingsFile), 'utf8'));
    return Array.isArray(data) ? data.filter((a) => a && a.address) : [];
  } catch { return []; }
}
function saveAddresses(settingsFile, list) {
  const file = addressFile(settingsFile);
  fs.mkdirSync(path.dirname(file), { recursive: true });
  fs.writeFileSync(file, JSON.stringify(list, null, 2), { mode: 0o600 });
}
function addAddress(settingsFile, address, label) {
  const list = loadAddresses(settingsFile);
  if (!list.some((a) => a.address === address)) {
    list.push({ address, label: label || '', createdAt: Date.now() });
    saveAddresses(settingsFile, list);
  }
  return list;
}
function setLabel(settingsFile, address, label) {
  const list = loadAddresses(settingsFile);
  const item = list.find((a) => a.address === address);
  if (!item) throw new Error('That address is not in your address list.');
  item.label = String(label || '').slice(0, 60);
  saveAddresses(settingsFile, list);
  return list;
}
/* Received total per address from wallet transaction outputs. This is
   what the node can prove per address. Spent outputs are not attributed
   per address by the node, so the UI labels this received, not balance,
   unless the address received and never funded a spend it cannot see. */
function receivedByAddress(transactions) {
  const totals = {};
  for (const tx of transactions || []) {
    for (const out of tx.output_details || tx.detail_outputs || []) {
      if (out && out.address) {
        totals[out.address] = (totals[out.address] || 0n) + BigInt(out.amount || 0);
      }
    }
  }
  return totals;
}
module.exports = { loadAddresses, addAddress, setLabel, receivedByAddress };
