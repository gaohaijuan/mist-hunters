class_name Analytics
extends Node
## Play statistics through Google Analytics for Firebase (Android bridge
## android_bridge/.../HordeFirebase.java, built in by tools/android/build_android.ps1).
## main.gd creates the one instance (Analytics.inst); everything else calls the
## static Analytics.event(), which does nothing when there is no instance.
##
## Backends:
##   firebase  Android build with the bridge and the Firebase config in it
##   preview   debug builds on desktop (the Windows test build): every event is
##             appended to user://analytics_preview.log so it can be checked
##   none      anything else (headless tests, release desktop builds)
##
## Consent: the Android build starts with collection off and every consent type
## denied (manifest). Events wait in a queue until Ads reports UMP's answer
## (apply_consent), then collection follows the player's switch in settings
## (profile "analytics", on by default) and consent mode v2 follows UMP: outside
## GDPR everything is granted; under GDPR each type comes from the TCF purposes
## the player agreed to; while consent is required but not given, everything is
## denied (Firebase then sends only cookieless pings). If UMP never answers
## (no network) the queue is released after CONSENT_WAIT seconds with every
## consent type denied.
##
## Events (GA4 names, ≤ 40 characters, ≤ 25 parameters, strings ≤ 100):
##   screen_view {screen_name, screen_class}         menu pages and the battle
##   run_start {map, diff, runs}                     a run begins
##   level_up {level, character}                     in-run level
##   run_end {map, diff, result, time_s, level, kills, crystals, endless}
##   ad_offer / ad_show / ad_reward / ad_fail {placement[, reason]}
##   ad_impression {ad_platform, ad_source, ad_format, ad_unit_name, value, currency}

const BRIDGE := "HordeFirebase"
const PREVIEW_LOG := "user://analytics_preview.log"
const CONSENT_WAIT := 20.0
const QUEUE_MAX := 200

static var inst: Analytics = null

var mode := "none"
var bridge: Object = null
var player_on := true            # settings switch
var consent_ready := false
var consent := {"analytics": false, "ad_storage": false, "ad_user_data": false, "ad_personalization": false}
var queue: Array = []            # [name, params] logged before consent
var recent: Array = []           # last events, for tests and the preview
var wait_t := CONSENT_WAIT
var _name_re := RegEx.create_from_string("^[A-Za-z][A-Za-z0-9_]{0,39}$")

## Creates the instance under `parent`. force_mode "" picks by platform.
static func setup(parent: Node, force_mode := "") -> Analytics:
	var a := Analytics.new()
	a.name = "Analytics"
	a.mode = force_mode if force_mode != "" else _pick_mode()
	if a.mode == "firebase":
		a.bridge = Engine.get_singleton(BRIDGE)
		if a.bridge == null or not bool(a.bridge.available()):
			a.mode = "none"
			a.bridge = null
	if a.mode != "firebase":
		a.consent_ready = true      # nothing to wait for off Android
	inst = a
	parent.add_child(a)
	return a

static func _pick_mode() -> String:
	if Engine.has_singleton(BRIDGE):
		return "firebase"
	if OS.is_debug_build() and not OS.has_feature("mobile") and DisplayServer.get_name() != "headless":
		return "preview"
	return "none"

func _exit_tree() -> void:
	if inst == self:
		inst = null

func _process(delta: float) -> void:
	if consent_ready:
		set_process(false)
		return
	wait_t -= delta
	if wait_t <= 0.0:
		apply_consent({"consent": 0})

## Logs one event (no-op without an instance or with statistics switched off).
static func event(ev: String, params := {}) -> void:
	if inst != null:
		inst._log(ev, params)

## The player's switch in settings.
static func set_player_enabled(on: bool) -> void:
	if inst != null:
		inst._set_player(on)

func _set_player(on: bool) -> void:
	player_on = on
	if not on:
		queue.clear()
	if mode == "firebase" and consent_ready:
		bridge.setCollection(on)

## UMP's answer (Ads._on_ump_done): {"consent", "gdpr", "purposes", …} as HordeAds.umpStatus() gives it.
func apply_consent(status: Dictionary) -> void:
	consent = consent_from(status)
	var first := not consent_ready
	consent_ready = true
	if mode == "firebase":
		bridge.setConsent(consent.analytics, consent.ad_storage, consent.ad_user_data, consent.ad_personalization)
		bridge.setCollection(player_on)
	if first:
		var q := queue
		queue = []
		for e in q:
			_send(e[0], e[1])

## Consent mode v2 from UMP's status and the IAB TCF purpose consents:
## purpose 1 store/access on a device, 3 and 4 personalised ads profile/selection,
## 7 measure ad performance.
static func consent_from(status: Dictionary) -> Dictionary:
	var c := int(status.get("consent", 0))
	var gdpr := int(status.get("gdpr", -1))
	var p := String(status.get("purposes", ""))
	var has := func(i: int) -> bool: return p.length() >= i and p[i - 1] == "1"
	if c == 1 or (c == 3 and gdpr != 1):
		return {"analytics": true, "ad_storage": true, "ad_user_data": true, "ad_personalization": true}
	if c == 3:
		return {"analytics": has.call(1), "ad_storage": has.call(1), "ad_user_data": has.call(1) and has.call(7),
			"ad_personalization": has.call(3) and has.call(4)}
	return {"analytics": false, "ad_storage": false, "ad_user_data": false, "ad_personalization": false}

func _log(ev: String, params: Dictionary) -> void:
	if not player_on:
		return
	if not _name_re.search(ev):
		push_warning("Analytics: bad event name " + ev)
		return
	var clean := {}
	for k in params:
		if clean.size() >= 25:
			break
		var key := String(k)
		if not _name_re.search(key):
			continue
		var v = params[k]
		if v is bool:
			v = 1 if v else 0
		elif not (v is int or v is float):
			v = String(v).left(100)
		clean[key] = v
	if not consent_ready:
		if queue.size() < QUEUE_MAX:
			queue.append([ev, clean])
		return
	_send(ev, clean)

func _send(ev: String, params: Dictionary) -> void:
	recent.append([ev, params])
	if recent.size() > QUEUE_MAX:
		recent.pop_front()
	match mode:
		"firebase":
			bridge.logEvent(ev, JSON.stringify(params))
		"preview":
			var f := FileAccess.open(PREVIEW_LOG, FileAccess.READ_WRITE if FileAccess.file_exists(PREVIEW_LOG) else FileAccess.WRITE)
			if f != null:
				f.seek_end()
				f.store_line("%s\t%s\t%s" % [Time.get_datetime_string_from_system(), ev, JSON.stringify(params)])
