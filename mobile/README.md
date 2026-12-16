# Embedded node for Android

The ANT node runs inside the Android app. The Go library in this
folder is bound with gomobile into `antmobile.aar`, the archive is
packaged inside the APK, and Kotlin calls it on a background thread
and forwards JSON text to Flutter through the platform channel named
in the app contract. There is no pairing step, no node address to
type, and no credential to paste, anywhere in the app.

Build the library for arm64 only:

```shell
sh mobile/build_android.sh
```

The archive lands at `android_app/android/app/libs/antmobile.aar`.
Gradle then depends on that archive file and the app packages the
arm64 native library inside the APK.

How it works:

* `Start(dataDir, neutrinoPeer)` writes the node configuration into
  private app storage, starts the daemon in process, and waits until
  the loopback REST service answers. The configuration is regenerated
  on every start and is never shown in the interface.
* The chain backend is neutrino, the light client. The network is
  regtest. Every other network is named as off in the configuration,
  and the daemon network guard refuses mainnet, testnet, testnet4,
  simnet and signet before any listener starts.
* `neutrinoPeer` is an optional regtest chain peer in host and port
  form, supplied by the test harness that launches the app. It is
  node configuration only and never appears in the wallet interface.
  With no peer the node still starts and creates the wallet, the
  identity, balances, addresses and invoices. Chain sync, channel
  funding and payments need a reachable peer.
* RPC and REST listen on loopback only, on ports picked free at
  start. The peer listener is off and network bootstrap is off.
  Outbound peer connection still works through `ConnectPeer`.
* The daemon generates its own admin macaroon inside private storage
  after wallet creation. This package reads that file only to attach
  it to loopback requests inside the same process. The value never
  crosses into Kotlin or Dart, and is never shown or logged.
* `Call(method, path, bodyJSON)` is allowlisted to the wallet routes
  the app uses. It cannot bake a macaroon, stop the daemon, or reach
  any other local service. Typed wrappers cover wallet state, seed
  generation, wallet creation, unlock, identity, balances, address,
  invoice create and decode, payment, coin send, fee estimate, peer
  connect and list, channel open, close and list, activity,
  watchtower, channel backup state, and scrubbed node logs.
* Recovery words return from `GenSeed` to the caller for the one
  secure backup screen only. This package never logs request bodies
  or responses, because wallet creation carries the password and the
  words. Error text never echoes a request body.
* `Stop()` shuts the daemon down gracefully. The supported Android
  lifecycle is one node start per app process. After a stop, recycle
  the process before the next start.

Kotlin side sketch. Run every call off the main thread, parse the
JSON text into a map, and hand that map to Flutter:

```kotlin
import antmobile.Antmobile

val dataDir = File(filesDir, "antnode").absolutePath
val status = Antmobile.start(dataDir, neutrinoPeerFromHarness)
val info = Antmobile.getInfo()
val words = Antmobile.genSeed()
```

Harness proof on a development machine:

```shell
ANT_EMBEDDED_HARNESS=1 go test -tags "autopilotrpc chainrpc invoicesrpc neutrinorpc peersrpc signrpc switchrpc walletrpc watchtowerrpc" -run TestEmbeddedNodeHarness -v ./mobile/
```

The harness starts the real daemon on regtest with neutrino, creates
a wallet, checks identity, balance, address and invoice, proves peer
connect, channel open and payment fail cleanly with nobody there,
restarts, unlocks, and scans every log and config file for the
recovery words, the wallet password and the internal macaroon value.

Limits, stated plainly:

* Regtest only. Mainnet stays refused until the mainnet gate in the
  aether package is satisfied by the operator.
* No public bootstrap peers exist yet, so a fresh phone with no
  harness peer has nobody to sync from or open a channel with.
* The library is large because it carries the whole node. Measure
  the archive and the APK on every build and report the sizes.
* Background execution on Android is the app layer job. The node
  runs while the app process lives. A foreground service decision
  belongs with the app integration.

The older generated binding flow below is kept for reference. The
embedded library above is the supported Android path and needs no
generated stubs.

---

# Building mobile libraries

## Prerequisites

To build for iOS, you need to run macOS with either 
[Command Line Tools](https://developer.apple.com/download/all/?q=command%20line%20tools) 
or [Xcode](https://apps.apple.com/app/xcode/id497799835) installed.

To build for Android, you need either 
[Android Studio](https://developer.android.com/studio) or 
[Command Line Tools](https://developer.android.com/studio#downloads) installed, which in turn must be used to install [Android NDK](https://developer.android.com/ndk/).


### Go and Go mobile

First, follow the instructions to [install
Go](https://github.com/novamailinc/ant/blob/master/docs/INSTALL.md#building-a-development-version-from-source).

### Docker

Install and run [Docker](https://www.docker.com/products/docker-desktop).

### Make

Check that `make` is available by running the following command without errors:

```shell
make --version
```

## Building the libraries

Note that `gomobile` only supports building projects from `$GOPATH` at this 
point. However, with the introduction of Go modules, the source code files are 
no longer installed there by default.

```shell
git clone https://github.com/novamailinc/ant.git $GOPATH/src/github.com/novamailinc/ant
```

Finally, let’s change directory to the newly created ant folder inside `$GOPATH`:

```shell
cd $GOPATH/src/github.com/novamailinc/ant
```

It is not recommended building from the master branch for mainnet. To check out
the latest tagged release of ant, run

```shell
git checkout $(git describe --match "v[0-9]*" --abbrev=0)
```

Then, install [Go mobile](https://github.com/golang/go/wiki/Mobile) and
initialize it:

```shell
go install golang.org/x/mobile/cmd/gomobile
gomobile init
```

### iOS

```shell
make ios
```

The Xcode framework file will be found in `mobile/build/ios/Lndmobile.xcframework`.

### Android

```shell
make android
```

The AAR library file will be found in `mobile/build/android/Lndmobile.aar`.

---
Tip: `make mobile` will build both iOS and Android libraries.

---

## Generating proto definitions

In order to call the methods in the generated library, the serialized proto for
the given RPC call must be provided. Similarly, the response will be a
serialized proto.

### iOS

In order to generate protobuf definitions for iOS, add `--swift_out=.` to the
first `protoc` invocation found in [ `gen_protos.sh` ](../lnrpc/gen_protos.sh).

Then, some changes to [Dockerfile](../lnrpc/Dockerfile) need to be done in
order to use the [Swift protobuf](https://github.com/apple/swift-protobuf)
plugin with protoc:

1. Replace the base image with `FROM swift:focal` so that Swift can be used.
2. `clang-format='1:7.0*'` is unavailable in Ubuntu Focal. Change that to
`clang-format='1:10.0*'`.
3. On the next line, install Go and set the environment variables by adding the
following commands:

```
RUN apt-get install -y wget \
    && wget -c https://dl.google.com/go/go1.27.5.linux-amd64.tar.gz -O - \
    | tar -xz -C /usr/local
ENV GOPATH=/go
ENV PATH=$PATH:/usr/local/go/bin:/go/bin
```

4. At the end of the file, just above `CMD`, add the following `RUN` command.
This will download and compile the latest tagged release of Swift protobuf.

```
RUN git clone https://github.com/apple/swift-protobuf.git \
&& cd swift-protobuf \ 
&& git checkout $(git describe --tags --abbrev=0) \
&& swift build -c release \
&& mv .build/release/protoc-gen-swift /bin
```

Finally, run `make rpc`.

Tip: The generated Swift files will be found in various folders. If you’d like
to move them to the same folder as the framework file, run

```shell
find . -name "*.swift" -print0 | xargs -0 -I {} mv {} mobile/build/ios
```

`Lndmobile.xcframework` and all Swift files should now be added to your Xcode
project. You will also need to add [Swift Protobuf](https://github.com/apple/swift-protobuf)
to your project to support the generated code.  

### Android

#### First option:

In order to generate protobuf definitions for Android, add `--java_out=.`

to the first `protoc` invocation found in
[ `gen_protos.sh` ](../lnrpc/gen_protos.sh). Then, run `make rpc`.


#### Second option (preferable):

- You have to install the profobuf plugin to your Android application. 
Please, follow this link https://github.com/google/protobuf-gradle-plugin.
- Add this line to your `app build.gradle` file.
```shell
classpath "com.google.protobuf:protobuf-gradle-plugin:0.8.17"
```
- Create a `proto` folder under the `main` folder.

![proto_folder](docs/proto_folder.png)

- Add `aar` file to libs folder.

- After that add these lines to your `module's` `build.gradle` file:

```shell
plugins {
    id "com.google.protobuf"
}

android {
    sourceSets {
        main {
            proto {

            }
        }
    }
}

dependencies {
    implementation fileTree(dir: "libs", include: ["*.jar"])
    implementation "com.google.protobuf:protobuf-javalite:${rootProject.ext.javalite_version}"
}

protobuf {
    protoc {
        artifact = "com.google.protobuf:protoc:${rootProject.ext.protoc_version}"
    }
    generateProtoTasks {
        all().each { task ->
            task.builtins {
                java {
                    option "lite"
                }
            }
        }
    }
}
```
- Then, copy all the proto files from `ant/lnrpc` to your `proto` folder, saving the structure.
- Build the project and wait until you see the generated Java proto files in the `build` folder.


--- 
*Note:*

If Android Studio tells you that the `aar` file cannot be included into the `app-bundle`, this is a workaround:

1. Create a separate gradle module
2. Remove everything from there and leave only `aar` and `build.gradle`.

![separate_gradle_module](docs/separate_gradle_module.png)

3. Gradle file should contain only these lines:

```shell
configurations.maybeCreate("default")
artifacts.add("default", file('Lndmobile.aar'))
```

4. In `dependencies` add this line instead of depending on `libs` folder:
```shell
implementation project(":antmobile", { "default" })
```
--- 

## Calling the API

In ANT v0.15+ all API methods have prefixed the generated methods with the subserver name. This is required to support subservers with name conflicts.

e.g. `QueryScores` is now `AutopilotQueryScores`. `GetBlockHeader` is now `NeutrinoKitGetBlockHeader`.

## API docs

- [ANT gRPC API Reference](https://api.aether.community)
- [ANT Builder’s Guide](https://docs.aether.engineering)
