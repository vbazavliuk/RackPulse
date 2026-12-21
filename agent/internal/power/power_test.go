package power

import (
	"context"
	"errors"
	"testing"
)

func TestPowerDisabledByDefault(t *testing.T) {
	called := false
	ctrl := NewController(false, func(ctx context.Context, name string, args ...string) error {
		called = true
		return nil
	})

	if err := ctrl.Reboot(context.Background()); !errors.Is(err, ErrPowerDisabled) {
		t.Fatalf("expected ErrPowerDisabled on Reboot, got %v", err)
	}
	if err := ctrl.Shutdown(context.Background()); !errors.Is(err, ErrPowerDisabled) {
		t.Fatalf("expected ErrPowerDisabled on Shutdown, got %v", err)
	}
	if called {
		t.Fatal("command runner must not be called when allowPower=false")
	}
}

func TestPowerExecutesWhenEnabled(t *testing.T) {
	var lastCmd string
	var lastArg string
	ctrl := NewController(true, func(ctx context.Context, name string, args ...string) error {
		lastCmd = name
		if len(args) > 0 {
			lastArg = args[0]
		}
		return nil
	})

	if err := ctrl.Reboot(context.Background()); err != nil {
		t.Fatalf("unexpected reboot error: %v", err)
	}
	if lastCmd != "systemctl" || lastArg != "reboot" {
		t.Fatalf("unexpected reboot command: %s %s", lastCmd, lastArg)
	}

	if err := ctrl.Shutdown(context.Background()); err != nil {
		t.Fatalf("unexpected shutdown error: %v", err)
	}
	if lastCmd != "systemctl" || lastArg != "poweroff" {
		t.Fatalf("unexpected shutdown command: %s %s", lastCmd, lastArg)
	}
}
