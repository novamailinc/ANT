package contractcourt

import (
	"github.com/novamailinc/ant/channeldb"
	"github.com/novamailinc/ant/graph/db/models"
)

type mockHTLCNotifier struct {
	HtlcNotifier

	finalHtlcEvents []finalHtlcEvent
}

type finalHtlcEvent struct {
	key  models.CircuitKey
	info channeldb.FinalHtlcInfo
}

func (m *mockHTLCNotifier) NotifyFinalHtlcEvent(key models.CircuitKey,
	info channeldb.FinalHtlcInfo) {

	m.finalHtlcEvents = append(m.finalHtlcEvents, finalHtlcEvent{
		key:  key,
		info: info,
	})
}
