package contractcourt

import (
	"testing"

	"github.com/novamailinc/ant/kvdb"
)

func TestMain(m *testing.M) {
	kvdb.RunTests(m)
}
