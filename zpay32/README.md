zpay32
=======

[![Build Status](http://img.shields.io/travis/aethernetwork/ant.svg)](https://travis-ci.org/aethernetwork/ant) 
[![MIT licensed](https://img.shields.io/badge/license-MIT-blue.svg)](https://github.com/novamailinc/ant/blob/master/LICENSE)
[![GoDoc](https://img.shields.io/badge/godoc-reference-blue.svg)](http://godoc.org/github.com/novamailinc/ant/zpay32)

The zpay32 package implements a basic scheme for the encoding of payment
requests between two `ant` nodes within the AETHER NETWORK. The zpay32
encoding scheme uses the
[zbase32](https://philzimmermann.com/docs/human-oriented-base-32-encoding.txt)
scheme along with a checksum to encode a serialized payment request.

The payment request serialized by the package consist of: the destination's
public key, the payment hash to use for the payment, and the value of payment
to send.

## Installation and Updating

```shell
$  go get -u github.com/novamailinc/ant/zpay32
```
