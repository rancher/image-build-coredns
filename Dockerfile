ARG BCI_IMAGE=registry.suse.com/bci/bci-nano:16.0
ARG GO_IMAGE=rancher/hardened-build-base:v1.26.12b2

# Image that provides cross compilation tooling.
FROM --platform=$BUILDPLATFORM rancher/mirrored-tonistiigi-xx:1.6.1 AS xx

FROM --platform=$BUILDPLATFORM ${GO_IMAGE} AS base-builder
# copy xx scripts to your build stage
COPY --from=xx / /
RUN apk add --no-cache file git

# setup the coredns build
FROM --platform=$BUILDPLATFORM base-builder AS coredns-builder
ARG PKG=github.com/coredns/coredns
ARG TAG
RUN git clone --depth=1 https://${PKG}.git $GOPATH/src/${PKG}
WORKDIR $GOPATH/src/${PKG}
RUN git fetch --all --tags --prune
RUN git checkout tags/${TAG} -b ${TAG}
COPY go-mod-overrides ./go-mod-overrides
RUN go-mod-replacer -local ./go-mod-overrides
# cross-compilation setup
ARG TARGETPLATFORM
RUN xx-go --wrap && \
    GO_LDFLAGS="-s -w -X ${PKG}/coremain.GitCommit=$(git rev-parse --short HEAD)" \
    GOFIPS140=v1.26.0 go-build-static.sh -gcflags=-trimpath=${GOPATH}/src -o bin/coredns .
RUN go-assert-static.sh bin/*
RUN xx-verify --static bin/*
RUN go-assert-fips.sh bin/coredns

RUN install bin/* /usr/local/bin
RUN coredns --version

FROM ${BCI_IMAGE} AS coredns
COPY --from=coredns-builder /usr/local/bin/coredns /coredns
ENTRYPOINT ["/coredns"]
