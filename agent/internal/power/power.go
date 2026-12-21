package power

import (
	"context"
	"errors"
	"os/exec"
)

var ErrPowerDisabled = errors.New("power actions are disabled; start agent with --allow-power")

type CommandRunner func(ctx context.Context, name string, args ...string) error

type Controller struct {
	allowPower bool
	run        CommandRunner
}

func NewController(allowPower bool, runner CommandRunner) *Controller {
	if runner == nil {
		runner = func(ctx context.Context, name string, args ...string) error {
			return exec.CommandContext(ctx, name, args...).Run()
		}
	}
	return &Controller{allowPower: allowPower, run: runner}
}

func (c *Controller) IsAllowed() bool {
	return c.allowPower
}

func (c *Controller) Reboot(ctx context.Context) error {
	if !c.allowPower {
		return ErrPowerDisabled
	}
	return c.run(ctx, "systemctl", "reboot")
}

func (c *Controller) Shutdown(ctx context.Context) error {
	if !c.allowPower {
		return ErrPowerDisabled
	}
	return c.run(ctx, "systemctl", "poweroff")
}
