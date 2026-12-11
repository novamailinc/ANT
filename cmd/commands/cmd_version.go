package commands

import (
	"fmt"

	"github.com/novamailinc/ant/build"
	"github.com/novamailinc/ant/lnrpc/antclipb"
	"github.com/novamailinc/ant/lnrpc/verrpc"
	"github.com/urfave/cli"
)

var versionCommand = cli.Command{
	Name:  "version",
	Usage: "Display antcli and ant version info.",
	Description: `
	Returns version information about both antcli and ant. If antcli is unable
	to connect to ant, the command fails but still prints the antcli version.
	`,
	Action: actionDecorator(version),
}

func version(ctx *cli.Context) error {
	ctxc := getContext()
	conn := getClientConn(ctx, false)
	defer conn.Close()

	versions := &antclipb.VersionResponse{
		Antcli: &verrpc.Version{
			Commit:        build.Commit,
			CommitHash:    build.CommitHash,
			Version:       build.Version(),
			AppMajor:      uint32(build.AppMajor),
			AppMinor:      uint32(build.AppMinor),
			AppPatch:      uint32(build.AppPatch),
			AppPreRelease: build.AppPreRelease,
			BuildTags:     build.Tags(),
			GoVersion:     build.GoVersion,
		},
	}

	client := verrpc.NewVersionerClient(conn)

	antVersion, err := client.GetVersion(ctxc, &verrpc.VersionRequest{})
	if err != nil {
		printRespJSON(versions)
		return fmt.Errorf("unable fetch version from ant: %w", err)
	}
	versions.Ant = antVersion

	printRespJSON(versions)

	return nil
}
