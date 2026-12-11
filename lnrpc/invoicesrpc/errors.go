package invoicesrpc

import (
	"google.golang.org/grpc/codes"
	"google.golang.org/grpc/status"
)

// ErrBoat12Disabled is returned by the BOAT 12 offer methods that need the
// offer store when the node runs without the BOAT 12 runtime or without an
// offer store. DecodeOffer needs no store, so it returns it only when the
// server has no BOAT 12 backend.
var ErrBoat12Disabled = status.Error(codes.FailedPrecondition, "BOAT 12 "+
	"offers are disabled: start ant with --protocol.boat12-offers and "+
	"--db.use-native-sql")
