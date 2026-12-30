#!/bin/sh
# Runs only in the Go build stage; no Go toolchain is copied into the runtime image.
set -eu
plugin="${1:?plugin required}"
target_arch="${2:?target architecture required}"
case "$target_arch" in amd64|arm64) ;; *) echo "Unsupported architecture: $target_arch" >&2; exit 1 ;; esac
case "$plugin" in
  buildx)
    module=github.com/docker/buildx
    upstream=v0.39.0
    dependency=github.com/moby/go-archive
    fixed=v0.3.3
    package=./cmd/buildx
    version_symbol=github.com/docker/buildx/version.Version
    ;;
  compose)
    module=github.com/docker/compose/v5
    upstream=v5.7.2
    dependency=golang.org/x/net
    fixed=v0.64.0
    package=./cmd
    version_symbol=github.com/docker/compose/v5/internal.Version
    ;;
  *) echo "Unsupported plugin: $plugin" >&2; exit 1 ;;
esac

export GOPROXY=https://proxy.golang.org GOSUMDB=sum.golang.org
go mod download "$module@$upstream"
mkdir -p "/src/$plugin" /out
cp -R "$(go env GOPATH)/pkg/mod/$module@$upstream/." "/src/$plugin/"
chmod -R u+w "/src/$plugin"
cd "/src/$plugin"
go mod edit "-require=$dependency@$fixed" \
  -require=golang.org/x/net@v0.64.0 \
  -require=github.com/klauspost/compress@v1.20.2
go mod download "$dependency" golang.org/x/net github.com/klauspost/compress
GOARCH="$target_arch" go build -mod=mod -trimpath \
  -ldflags "-s -w -X $version_symbol=$upstream-compmaster.2" \
  -o "/out/docker-$plugin" "$package"
# Fail the build if module resolution ever stops selecting the patched dependency.
go version -m "/out/docker-$plugin" | grep -F "$dependency" | grep -F "$fixed"
go version -m "/out/docker-$plugin" | grep -F 'golang.org/x/net' | grep -F 'v0.64.0'
go version -m "/out/docker-$plugin" | grep -F 'github.com/klauspost/compress' | grep -F 'v1.20.2'
