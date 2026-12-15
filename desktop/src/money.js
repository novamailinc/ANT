'use strict';
/* Exact Bitcoin denomination handling.
   One BTC is 100000000 satoshis. All conversion uses integer string
   arithmetic through BigInt, never floating point, so values such as
   0.001 BTC are represented exactly. */
(function (root, factory) {
  const api = factory();
  if (typeof module === 'object' && module.exports) module.exports = api;
  else root.AntMoney = api;
})(typeof self !== 'undefined' ? self : this, function () {
  const SATS_PER_BTC = 100000000n;

  function toSatsBigInt(value) {
    if (typeof value === 'bigint') return value;
    if (value === undefined || value === null || value === '') return 0n;
    const text = String(value).trim();
    if (!/^-?\d+$/.test(text)) throw new Error('Satoshi value must be a whole number.');
    return BigInt(text);
  }

  /* Format satoshis as a normal BTC amount, for example 100000 becomes
     0.001 and 4946530 becomes 0.0494653. Trailing zeros are trimmed,
     but no digit is ever rounded. */
  function satsToBtc(value) {
    let sats = toSatsBigInt(value);
    const sign = sats < 0n ? '-' : '';
    if (sats < 0n) sats = -sats;
    const whole = sats / SATS_PER_BTC;
    const frac = String(sats % SATS_PER_BTC).padStart(8, '0').replace(/0+$/, '');
    return sign + whole.toString() + (frac ? '.' + frac : '');
  }

  /* Fixed eight decimal form, for example 0.00100000. Used where the
     operator must see the full precision of a cap or a review amount. */
  function satsToBtcFixed(value) {
    let sats = toSatsBigInt(value);
    const sign = sats < 0n ? '-' : '';
    if (sats < 0n) sats = -sats;
    const whole = sats / SATS_PER_BTC;
    const frac = String(sats % SATS_PER_BTC).padStart(8, '0');
    return sign + whole.toString() + '.' + frac;
  }

  function formatBtc(value) {
    return satsToBtc(value) + ' BTC';
  }

  function formatBtcFixed(value) {
    return satsToBtcFixed(value) + ' BTC';
  }

  function formatSats(value) {
    const sats = toSatsBigInt(value);
    const sign = sats < 0n ? '-' : '';
    const digits = (sats < 0n ? -sats : sats).toString();
    return sign + digits.replace(/\B(?=(\d{3})+(?!\d))/g, ',') + ' sats';
  }

  /* Parse an operator entered BTC amount into exact satoshis.
     Accepts forms such as 1, 0.001, 0.00100000 and 100.
     Rejects exponent notation, commas, signs by default, empty input,
     and anything beyond eight decimal places, because a ninth decimal
     cannot be represented in satoshis and must never be rounded. */
  function parseBtcToSats(input, options) {
    const opts = options || {};
    const text = String(input === undefined || input === null ? '' : input).trim();
    if (!text) throw new Error('Enter an amount in BTC, for example 0.001.');
    if (/[eE,]/.test(text)) throw new Error('Enter the amount as plain BTC digits, for example 0.001.');
    const match = /^(-?)(\d+)(?:\.(\d+))?$/.exec(text) || /^(-?)\.(\d+)$/.exec(text);
    if (!match) throw new Error('Enter a valid BTC amount, for example 0.001.');
    let sign = '';
    let whole = '0';
    let frac = '';
    if (match.length === 4) {
      sign = match[1]; whole = match[2]; frac = match[3] || '';
    } else {
      sign = match[1]; frac = match[2] || '';
    }
    if (sign && !opts.allowNegative) throw new Error('Amount cannot be negative.');
    if (frac.length > 8) {
      throw new Error('BTC amounts support at most 8 decimal places. The smallest unit is 0.00000001 BTC.');
    }
    const sats = BigInt(whole) * SATS_PER_BTC + BigInt((frac + '00000000').slice(0, 8) || '0');
    return sign ? -sats : sats;
  }

  /* Parse and return a JavaScript number only when the satoshi value is
     exactly representable. Channel capacity up to the 100 BTC cap and
     every realistic wallet amount sit far inside the safe range. */
  function parseBtcToSatsNumber(input, options) {
    const sats = parseBtcToSats(input, options);
    if (sats > BigInt(Number.MAX_SAFE_INTEGER) || sats < -BigInt(Number.MAX_SAFE_INTEGER)) {
      throw new Error('Amount is too large to represent exactly.');
    }
    return Number(sats);
  }

  return {
    SATS_PER_BTC,
    toSatsBigInt,
    satsToBtc,
    satsToBtcFixed,
    formatBtc,
    formatBtcFixed,
    formatSats,
    parseBtcToSats,
    parseBtcToSatsNumber
  };
});
