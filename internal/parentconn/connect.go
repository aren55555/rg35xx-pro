package parentconn

import (
	"bytes"
	"context"
	"errors"
	"fmt"
	"math"
	"net/http"
	"strings"
	"time"

	"connectrpc.com/connect"

	"github.com/aren55555/rg35xx-pro/internal/cartridge"
	"github.com/aren55555/rg35xx-pro/internal/settings"
	"github.com/aren55555/rg35xx-pro/internal/settingspb"
	"github.com/aren55555/rg35xx-pro/internal/settingspb/settingspbconnect"
)

type ctxKeyClientIP struct{}

func clientIPFromCtx(ctx context.Context) string {
	if ip, ok := ctx.Value(ctxKeyClientIP{}).(string); ok {
		return ip
	}
	return ""
}

// wrapConnectHTTP stashes the remote client IP into context and promotes optional
// ?t=<token> and ?u=<unlock_token> query parameters into headers so Connect interceptors can verify them.
func (s *Session) wrapConnectHTTP(next http.Handler) http.Handler {
	return http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		ctx := context.WithValue(r.Context(), ctxKeyClientIP{}, clientIPFromReq(r))
		r = r.WithContext(ctx)
		if r.Header.Get("X-Parent-Token") == "" {
			if tok := r.URL.Query().Get("t"); tok != "" {
				r.Header.Set("X-Parent-Token", tok)
			}
		}
		if r.Header.Get("X-Parent-Unlock") == "" {
			if utok := r.URL.Query().Get("u"); utok != "" {
				r.Header.Set("X-Parent-Unlock", utok)
			}
		}
		w.Header().Set("Cache-Control", "no-store")
		next.ServeHTTP(w, r)
	})
}

func (s *Session) connectAuthInterceptor() connect.UnaryInterceptorFunc {
	return func(next connect.UnaryFunc) connect.UnaryFunc {
		return func(ctx context.Context, req connect.AnyRequest) (connect.AnyResponse, error) {
			tok := strings.TrimSpace(req.Header().Get("X-Parent-Token"))
			if tok == "" {
				auth := strings.TrimSpace(req.Header().Get("Authorization"))
				if len(auth) > 7 && strings.EqualFold(auth[:7], "Bearer ") {
					tok = strings.TrimSpace(auth[7:])
				}
			}
			if tok != s.token {
				return nil, connect.NewError(connect.CodePermissionDenied, errors.New("invalid token"))
			}

			proc := req.Spec().Procedure
			if s.passcodeConfigured() &&
				proc != settingspbconnect.ParentServiceGetAuthStatusProcedure &&
				proc != settingspbconnect.ParentServiceUnlockParentProcedure {
				unlockTok := strings.TrimSpace(req.Header().Get("X-Parent-Unlock"))
				if !s.isUnlockedToken(unlockTok) {
					return nil, connect.NewError(connect.CodeUnauthenticated, errors.New("parent passcode required"))
				}
			}
			return next(ctx, req)
		}
	}
}

type parentRPC struct {
	s *Session
}

func (p *parentRPC) GetAuthStatus(ctx context.Context, req *connect.Request[settingspb.GetAuthStatusRequest]) (*connect.Response[settingspb.GetAuthStatusResponse], error) {
	s := p.s
	s.noteClientContact(clientIPFromCtx(ctx), true, "")
	configured := s.passcodeConfigured()
	unlocked := !configured || s.isUnlockedToken(strings.TrimSpace(req.Header().Get("X-Parent-Unlock")))
	rem, fails := s.lockoutStatus()
	var remSec uint32
	if rem > 0 {
		remSec = uint32(math.Ceil(rem.Seconds()))
	}
	return connect.NewResponse(&settingspb.GetAuthStatusResponse{
		PasscodeConfigured:  configured,
		Unlocked:            unlocked,
		LockoutRemainingSec: remSec,
		FailedAttempts:      fails,
	}), nil
}

func (p *parentRPC) UnlockParent(ctx context.Context, req *connect.Request[settingspb.UnlockParentRequest]) (*connect.Response[settingspb.UnlockParentResponse], error) {
	s := p.s
	if !s.passcodeConfigured() {
		return connect.NewResponse(&settingspb.UnlockParentResponse{Unlocked: true}), nil
	}
	if rem, _ := s.lockoutStatus(); rem > 0 {
		secs := int(math.Ceil(rem.Seconds()))
		return nil, connect.NewError(connect.CodeResourceExhausted, fmt.Errorf("too many failed attempts; retry in %ds", secs))
	}

	ds := s.hooks.Settings.Snapshot()
	if !settings.VerifyPasscode(req.Msg.GetPasscode(), ds.ParentSecurity.PinHash) {
		lockout, fails := s.recordPasscodeFailure()
		s.noteClientContact(clientIPFromCtx(ctx), true, fmt.Sprintf("PASSCODE FAIL (%d)", fails))
		if lockout > 0 {
			return nil, connect.NewError(connect.CodeResourceExhausted, fmt.Errorf("incorrect passcode; locked for %ds", int(lockout.Seconds())))
		}
		return nil, connect.NewError(connect.CodeUnauthenticated, errors.New("incorrect passcode"))
	}

	s.resetPasscodeFailures()
	tok := s.issueUnlockToken()
	s.noteClientContact(clientIPFromCtx(ctx), true, "PARENT UNLOCKED!")
	if s.hooks.OnPing != nil {
		s.hooks.OnPing()
	}
	return connect.NewResponse(&settingspb.UnlockParentResponse{
		Unlocked:    true,
		UnlockToken: tok,
	}), nil
}

func (p *parentRPC) SetParentPasscode(ctx context.Context, req *connect.Request[settingspb.SetParentPasscodeRequest]) (*connect.Response[settingspb.SetParentPasscodeResponse], error) {
	s := p.s
	configured := s.passcodeConfigured()

	if configured {
		if rem, _ := s.lockoutStatus(); rem > 0 {
			secs := int(math.Ceil(rem.Seconds()))
			return nil, connect.NewError(connect.CodeResourceExhausted, fmt.Errorf("too many failed attempts; retry in %ds", secs))
		}
		ds := s.hooks.Settings.Snapshot()
		if !settings.VerifyPasscode(req.Msg.GetCurrentPasscode(), ds.ParentSecurity.PinHash) {
			lockout, _ := s.recordPasscodeFailure()
			if lockout > 0 {
				return nil, connect.NewError(connect.CodeResourceExhausted, fmt.Errorf("incorrect current passcode; locked for %ds", int(lockout.Seconds())))
			}
			return nil, connect.NewError(connect.CodeUnauthenticated, errors.New("incorrect current passcode"))
		}
	}

	if req.Msg.GetDisable() {
		if _, err := s.hooks.Settings.Update(func(ds *settingspb.DeviceSettings) {
			ds.ParentSecurity.PinEnabled = false
			ds.ParentSecurity.PinHash = ""
		}); err != nil {
			return nil, connect.NewError(connect.CodeInternal, err)
		}
		s.resetPasscodeFailures()
		s.invalidateUnlockTokens()
		s.noteClientContact(clientIPFromCtx(ctx), true, "PASSCODE REMOVED")
		if s.hooks.OnPing != nil {
			s.hooks.OnPing()
		}
		return connect.NewResponse(&settingspb.SetParentPasscodeResponse{
			PasscodeConfigured: false,
		}), nil
	}

	hash, err := settings.HashPasscode(req.Msg.GetNewPasscode())
	if err != nil {
		return nil, connect.NewError(connect.CodeInvalidArgument, err)
	}
	if _, err := s.hooks.Settings.Update(func(ds *settingspb.DeviceSettings) {
		ds.ParentSecurity.PinEnabled = true
		ds.ParentSecurity.PinHash = hash
	}); err != nil {
		return nil, connect.NewError(connect.CodeInternal, err)
	}
	s.resetPasscodeFailures()
	s.invalidateUnlockTokens()
	tok := s.issueUnlockToken()
	evt := "PASSCODE ENABLED"
	if configured {
		evt = "PASSCODE UPDATED"
	}
	s.noteClientContact(clientIPFromCtx(ctx), true, evt)
	if s.hooks.OnPing != nil {
		s.hooks.OnPing()
	}
	return connect.NewResponse(&settingspb.SetParentPasscodeResponse{
		PasscodeConfigured: true,
		UnlockToken:        tok,
	}), nil
}

func (p *parentRPC) GetStatus(ctx context.Context, _ *connect.Request[settingspb.GetStatusRequest]) (*connect.Response[settingspb.GetStatusResponse], error) {
	s := p.s
	s.noteClientContact(clientIPFromCtx(ctx), true, "")
	snap := s.Snapshot()
	ds := s.hooks.Settings.RedactedSnapshot()
	battPct, charging := -1, false
	if s.hooks.Battery != nil {
		battPct, charging = s.hooks.Battery()
	}
	theme := string(settings.ThemeIDFromProto(ds.Display.Theme))
	if s.hooks.Theme != nil {
		if t := s.hooks.Theme(); t != "" {
			theme = t
		}
	}
	return connect.NewResponse(&settingspb.GetStatusResponse{
		Device:              "RG35XX Pro (GAYMBOIII)",
		State:               snap.State.String(),
		Ssid:                snap.SSID,
		ClientIp:            snap.ClientIP,
		BatteryPct:          int32(battPct),
		Charging:            charging,
		Theme:               theme,
		Revision:            ds.Revision,
		ConsoleUnixSec:      time.Now().Unix(),
		ConsoleTime:         s.formattedConsoleTime(),
		ConsoleTz:           snap.Timezone,
		SessionRemainingSec: uint32(max(0, int(snap.SessionRemaining.Seconds()))),
		LastEvent:           snap.LastEvent,
		IdleRemainingSec:    uint32(max(0, int(s.idleRemaining().Seconds()))),
		BuildSha:            s.hooks.BuildSHA,
	}), nil
}

func (p *parentRPC) GetSettings(ctx context.Context, _ *connect.Request[settingspb.GetSettingsRequest]) (*connect.Response[settingspb.GetSettingsResponse], error) {
	s := p.s
	s.noteClientContact(clientIPFromCtx(ctx), true, "")
	return connect.NewResponse(&settingspb.GetSettingsResponse{
		Settings: s.hooks.Settings.RedactedSnapshot(),
	}), nil
}

func (p *parentRPC) UpdateSettings(ctx context.Context, req *connect.Request[settingspb.UpdateSettingsRequest]) (*connect.Response[settingspb.UpdateSettingsResponse], error) {
	s := p.s
	if req.Msg.GetSettings() == nil {
		return nil, connect.NewError(connect.CodeInvalidArgument, errors.New("settings payload is required"))
	}
	updated, err := s.hooks.Settings.Replace(req.Msg.GetSettings())
	if err != nil {
		return nil, connect.NewError(connect.CodeInternal, err)
	}
	s.applySettingsSideEffects(updated, clientIPFromCtx(ctx), fmt.Sprintf("SAVED REV %d", updated.Revision))
	return connect.NewResponse(&settingspb.UpdateSettingsResponse{
		Settings: settings.Redacted(updated),
	}), nil
}

func (p *parentRPC) ImportSettingsBinary(ctx context.Context, req *connect.Request[settingspb.ImportSettingsBinaryRequest]) (*connect.Response[settingspb.ImportSettingsBinaryResponse], error) {
	s := p.s
	raw := req.Msg.GetSettingsPb()
	if len(raw) == 0 || len(raw) > 256*1024 {
		return nil, connect.NewError(connect.CodeInvalidArgument, errors.New("settings_pb must be 1..262144 bytes"))
	}
	incoming, err := settings.UnmarshalBinary(raw)
	if err != nil {
		return nil, connect.NewError(connect.CodeInvalidArgument, err)
	}
	updated, err := s.hooks.Settings.Replace(incoming)
	if err != nil {
		return nil, connect.NewError(connect.CodeInternal, err)
	}
	s.applySettingsSideEffects(updated, clientIPFromCtx(ctx), fmt.Sprintf("IMPORTED REV %d", updated.Revision))
	return connect.NewResponse(&settingspb.ImportSettingsBinaryResponse{
		Settings: settings.Redacted(updated),
	}), nil
}

func (p *parentRPC) SyncClock(ctx context.Context, req *connect.Request[settingspb.SyncClockRequest]) (*connect.Response[settingspb.SyncClockResponse], error) {
	s := p.s
	unixSec := req.Msg.GetUnixSec()
	if unixSec < 1700000000 || unixSec > 4102444800 {
		return nil, connect.NewError(connect.CodeInvalidArgument, errors.New("unix_sec out of range"))
	}
	tzName := strings.TrimSpace(req.Msg.GetTimezone())
	tzOff := int(req.Msg.GetTzOffsetMinutes())

	var syncErr error
	if s.hooks.OnClockSync != nil {
		syncErr = s.hooks.OnClockSync(unixSec, tzName)
	} else {
		syncErr = applySystemClock(unixSec)
	}

	_, _ = s.hooks.Settings.Update(func(ds *settingspb.DeviceSettings) {
		ds.Clock.Timezone = tzName
		ds.Clock.TzOffsetMinutes = int32(tzOff)
		ds.Clock.LastSyncedUnixSec = unixSec
	})

	s.mu.Lock()
	s.clockSynced = true
	s.clockOffsetSec = unixSec - time.Now().Unix()
	s.tzOffsetMin = tzOff
	if tzName != "" {
		s.timezone = tzName
	}
	s.mu.Unlock()
	s.noteClientContact(clientIPFromCtx(ctx), true, "CLOCK SYNCED!")

	if s.hooks.OnPing != nil {
		s.hooks.OnPing()
	}

	resp := &settingspb.SyncClockResponse{
		Ok:          syncErr == nil,
		ConsoleTime: s.formattedConsoleTime(),
		ConsoleTz:   s.Snapshot().Timezone,
	}
	if syncErr != nil {
		resp.Note = syncErr.Error()
	}
	return connect.NewResponse(resp), nil
}

func (p *parentRPC) Ping(ctx context.Context, _ *connect.Request[settingspb.PingRequest]) (*connect.Response[settingspb.PingResponse], error) {
	s := p.s
	s.noteClientContact(clientIPFromCtx(ctx), true, "PING FROM PHONE!")
	if s.hooks.OnPing != nil {
		s.hooks.OnPing()
	}
	return connect.NewResponse(&settingspb.PingResponse{Ok: true}), nil
}

func (p *parentRPC) SetTheme(ctx context.Context, req *connect.Request[settingspb.SetThemeRequest]) (*connect.Response[settingspb.SetThemeResponse], error) {
	s := p.s
	theme := req.Msg.GetTheme()
	if theme == settingspb.ColorTheme_COLOR_THEME_UNSPECIFIED {
		return nil, connect.NewError(connect.CodeInvalidArgument, errors.New("theme is required"))
	}
	updated, err := s.hooks.Settings.Update(func(ds *settingspb.DeviceSettings) {
		ds.Display.Theme = theme
	})
	if err != nil {
		return nil, connect.NewError(connect.CodeInternal, err)
	}
	themeName := string(settings.ThemeIDFromProto(updated.Display.Theme))
	s.applySettingsSideEffects(updated, clientIPFromCtx(ctx), "COLOR -> "+strings.ToUpper(themeName))
	return connect.NewResponse(&settingspb.SetThemeResponse{Theme: updated.Display.Theme}), nil
}

func (p *parentRPC) AdjustSession(ctx context.Context, req *connect.Request[settingspb.AdjustSessionRequest]) (*connect.Response[settingspb.AdjustSessionResponse], error) {
	s := p.s
	var rem time.Duration
	var expUnix int64
	var evt string

	s.mu.Lock()
	now := time.Now()
	if req.Msg.GetClear() {
		s.sessionEnd = time.Time{}
		rem = 0
		expUnix = 0
		evt = "TIMER CLEARED"
	} else {
		mins := req.Msg.GetAddMinutes()
		if mins < 1 || mins > 240 {
			s.mu.Unlock()
			return nil, connect.NewError(connect.CodeInvalidArgument, errors.New("add_minutes must be 1..240"))
		}
		base := now
		if s.sessionEnd.After(now) {
			base = s.sessionEnd
		}
		s.sessionEnd = base.Add(time.Duration(mins) * time.Minute)
		rem = s.sessionEnd.Sub(now)
		expUnix = s.sessionEnd.Unix()
		evt = fmt.Sprintf("+%d MIN ADDED", mins)
	}
	s.mu.Unlock()
	s.noteClientContact(clientIPFromCtx(ctx), true, evt)

	_, _ = s.hooks.Settings.Update(func(ds *settingspb.DeviceSettings) {
		ds.PlayTime.ActiveSession.ExpiresUnixSec = expUnix
		if req.Msg.GetClear() {
			ds.PlayTime.ActiveSession.UnlimitedToday = false
			ds.PlayTime.ActiveSession.LockedNow = false
		}
	})

	if s.hooks.OnSessionUpdate != nil {
		s.hooks.OnSessionUpdate(rem)
	}
	if s.hooks.OnPing != nil {
		s.hooks.OnPing()
	}

	return connect.NewResponse(&settingspb.AdjustSessionResponse{
		SessionRemainingSec: uint32(max(0, int(rem.Seconds()))),
	}), nil
}

func (p *parentRPC) Disconnect(ctx context.Context, _ *connect.Request[settingspb.DisconnectRequest]) (*connect.Response[settingspb.DisconnectResponse], error) {
	s := p.s
	s.noteClientContact(clientIPFromCtx(ctx), true, "DISCONNECTING")
	go func() {
		time.Sleep(350 * time.Millisecond)
		s.Stop()
		if s.hooks.OnDisconnect != nil {
			s.hooks.OnDisconnect()
		}
	}()
	return connect.NewResponse(&settingspb.DisconnectResponse{Ok: true}), nil
}

func (p *parentRPC) ListCartridges(ctx context.Context, req *connect.Request[settingspb.ListCartridgesRequest]) (*connect.Response[settingspb.ListCartridgesResponse], error) {
	s := p.s
	if s.hooks.Cartridges == nil {
		return nil, connect.NewError(connect.CodeUnavailable, errors.New("cartridge store unavailable"))
	}
	s.noteClientContact(clientIPFromCtx(ctx), true, "")
	list, err := s.hooks.Cartridges.List()
	if err != nil {
		return nil, connect.NewError(connect.CodeInternal, err)
	}
	ds := s.hooks.Settings.Snapshot()
	unlockTok := strings.TrimSpace(req.Header().Get("X-Parent-Unlock"))
	items := make([]*settingspb.InstalledCartridge, 0, len(list))
	for _, inst := range list {
		items = append(items, s.installedToProto(inst, ds, unlockTok))
	}
	return connect.NewResponse(&settingspb.ListCartridgesResponse{Cartridges: items}), nil
}

func (p *parentRPC) InstallCartridge(ctx context.Context, req *connect.Request[settingspb.InstallCartridgeRequest]) (*connect.Response[settingspb.InstallCartridgeResponse], error) {
	s := p.s
	if s.hooks.Cartridges == nil {
		return nil, connect.NewError(connect.CodeUnavailable, errors.New("cartridge store unavailable"))
	}
	raw := req.Msg.GetArchiveGz()
	if len(raw) == 0 {
		return nil, connect.NewError(connect.CodeInvalidArgument, errors.New("archive_gz is required"))
	}

	keyring := cartridge.KeyringFromSettings(s.hooks.Settings.Snapshot())
	inst, pub, err := s.hooks.Cartridges.InstallArchive(bytes.NewReader(raw), keyring, cartridge.VerifyOptions{})
	if err != nil {
		code := connect.CodeInvalidArgument
		msg := err.Error()
		if strings.Contains(msg, "untrusted") || strings.Contains(msg, "disabled in device keyring") || strings.Contains(msg, "signature") {
			code = connect.CodePermissionDenied
		}
		return nil, connect.NewError(code, err)
	}

	s.hooks.Settings.SyncTitles([]settings.TitleSummary{
		{
			ID:             inst.Manifest.Id,
			Title:          inst.Manifest.Title,
			PolicyDefaults: inst.Manifest.PolicyDefaults,
		},
	})

	s.noteClientContact(clientIPFromCtx(ctx), true, "INSTALLED "+strings.ToUpper(inst.Manifest.Title))
	if s.hooks.OnCartridgesChanged != nil {
		s.hooks.OnCartridgesChanged()
	}
	if s.hooks.OnPing != nil {
		s.hooks.OnPing()
	}

	ds := s.hooks.Settings.Snapshot()
	return connect.NewResponse(&settingspb.InstallCartridgeResponse{
		Cartridge:             s.installedToProto(inst, ds, strings.TrimSpace(req.Header().Get("X-Parent-Unlock"))),
		VerifiedPublisherName: pub.Name,
	}), nil
}

func (p *parentRPC) UninstallCartridge(ctx context.Context, req *connect.Request[settingspb.UninstallCartridgeRequest]) (*connect.Response[settingspb.UninstallCartridgeResponse], error) {
	s := p.s
	if s.hooks.Cartridges == nil {
		return nil, connect.NewError(connect.CodeUnavailable, errors.New("cartridge store unavailable"))
	}
	id := strings.TrimSpace(req.Msg.GetId())
	if !cartridge.IsValidID(id) {
		return nil, connect.NewError(connect.CodeInvalidArgument, errors.New("invalid cartridge id"))
	}
	deleteSaves := req.Msg.GetDeleteSaves()
	if err := s.hooks.Cartridges.Uninstall(id, deleteSaves); err != nil {
		return nil, connect.NewError(connect.CodeNotFound, err)
	}

	s.noteClientContact(clientIPFromCtx(ctx), true, "REMOVED "+strings.ToUpper(id))
	if s.hooks.OnCartridgesChanged != nil {
		s.hooks.OnCartridgesChanged()
	}
	if s.hooks.OnPing != nil {
		s.hooks.OnPing()
	}
	return connect.NewResponse(&settingspb.UninstallCartridgeResponse{
		Id:           id,
		DeletedSaves: deleteSaves,
	}), nil
}

func (p *parentRPC) DiscoverCartridges(ctx context.Context, req *connect.Request[settingspb.DiscoverCartridgesRequest]) (*connect.Response[settingspb.DiscoverCartridgesResponse], error) {
	s := p.s
	if s.hooks.Cartridges == nil {
		return nil, connect.NewError(connect.CodeUnavailable, errors.New("cartridge store unavailable"))
	}
	s.noteClientContact(clientIPFromCtx(ctx), true, "CHECKING CATALOG...")

	ds := s.hooks.Settings.Snapshot()
	keyring := cartridge.KeyringFromSettings(ds)
	var fallbackURL string
	if ds.Network != nil && ds.Network.UpdatePolicy != nil {
		fallbackURL = ds.Network.UpdatePolicy.CatalogUrl
	}
	found, errs := cartridge.Discover(ctx, nil, keyring, s.hooks.Cartridges, fallbackURL, req.Msg.GetCatalogUrl())
	s.noteClientContact(clientIPFromCtx(ctx), true, fmt.Sprintf("FOUND %d REMOTE", len(found)))
	return connect.NewResponse(&settingspb.DiscoverCartridgesResponse{
		Cartridges: found,
		Errors:     errs,
	}), nil
}

func (p *parentRPC) InstallRemoteCartridge(ctx context.Context, req *connect.Request[settingspb.InstallRemoteCartridgeRequest]) (*connect.Response[settingspb.InstallRemoteCartridgeResponse], error) {
	s := p.s
	if s.hooks.Cartridges == nil {
		return nil, connect.NewError(connect.CodeUnavailable, errors.New("cartridge store unavailable"))
	}
	catalogURL := strings.TrimSpace(req.Msg.GetCatalogUrl())
	cartID := strings.TrimSpace(req.Msg.GetCartridgeId())
	if catalogURL == "" || !cartridge.IsValidID(cartID) {
		return nil, connect.NewError(connect.CodeInvalidArgument, errors.New("catalog_url and valid cartridge_id are required"))
	}

	s.noteClientContact(clientIPFromCtx(ctx), true, "FETCHING "+strings.ToUpper(cartID))
	ds := s.hooks.Settings.Snapshot()
	keyring := cartridge.KeyringFromSettings(ds)

	inst, pub, err := cartridge.InstallFromCatalog(ctx, nil, catalogURL, cartID, keyring, s.hooks.Cartridges, cartridge.VerifyOptions{})
	if err != nil {
		code := connect.CodeInvalidArgument
		msg := err.Error()
		if strings.Contains(msg, "untrusted") || strings.Contains(msg, "disabled in device keyring") || strings.Contains(msg, "signature") {
			code = connect.CodePermissionDenied
		}
		return nil, connect.NewError(code, err)
	}

	s.hooks.Settings.SyncTitles([]settings.TitleSummary{
		{
			ID:             inst.Manifest.Id,
			Title:          inst.Manifest.Title,
			PolicyDefaults: inst.Manifest.PolicyDefaults,
		},
	})
	s.noteClientContact(clientIPFromCtx(ctx), true, "LOADED "+strings.ToUpper(inst.Manifest.Title))
	if s.hooks.OnCartridgesChanged != nil {
		s.hooks.OnCartridgesChanged()
	}
	if s.hooks.OnPing != nil {
		s.hooks.OnPing()
	}

	return connect.NewResponse(&settingspb.InstallRemoteCartridgeResponse{
		Cartridge:             s.installedToProto(inst, s.hooks.Settings.Snapshot(), strings.TrimSpace(req.Header().Get("X-Parent-Unlock"))),
		VerifiedPublisherName: pub.Name,
	}), nil
}

func (s *Session) installedToProto(inst cartridge.Installed, ds *settingspb.DeviceSettings, unlockTok string) *settingspb.InstalledCartridge {
	coverURL := fmt.Sprintf("/api/v1/cartridges/%s/cover.png?t=%s", inst.Manifest.Id, s.token)
	if unlockTok != "" {
		coverURL += "&u=" + unlockTok
	}
	return &settingspb.InstalledCartridge{
		Manifest:   inst.Manifest,
		TotalBytes: inst.TotalBytes,
		Enabled:    settings.IsTitleEnabled(ds, inst.Manifest.Id),
		CoverUrl:   coverURL,
	}
}
