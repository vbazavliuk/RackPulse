FROM golang:1.23-alpine AS builder
WORKDIR /src

COPY go.mod ./
RUN go mod download

COPY . .
RUN go mod tidy && go test -v ./... && CGO_ENABLED=0 GOOS=linux go build -trimpath -ldflags="-s -w" -o /rackpulse-agent ./cmd/rackpulse-agent

FROM alpine:3.21
RUN apk add --no-cache ca-certificates
COPY --from=builder /rackpulse-agent /usr/local/bin/rackpulse-agent

EXPOSE 7311
ENTRYPOINT ["/usr/local/bin/rackpulse-agent"]
