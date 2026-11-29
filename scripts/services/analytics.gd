class_name Analytics
extends Node
## Play statistics through Google Analytics for Firebase (Android bridge
## android_bridge/.../HordeFirebase.java, built in by tools/android/build_android.ps1;
## studio standard: game-studio-pipeline 08). main.gd creates the one instance
## (Analytics.inst); everything else calls the static Analytics.event(), which
## does nothing without an instance.
##
## Backends:
##   firebase  Android build with the bridge and the Firebase config in it
##   preview   debug builds on desktop (the Windows test build): events that would
##             be sent are appended to user://analytics_preview.log
##   none      anything else (headless tests, release desktop builds). A release
##             build reports to Firebase only.
##
## Who is counted (company table, pipeline 08 §2 / baseline 33; Eligibility.statistics):
## nobody until the age answer — the manifest turns collection off and every
## consent type to denied. Outside the EEA/UK/Switzerland eligible players (18+;
## 13–17 only in open regions, analytics storage only) are counted automatically.
## In the EEA/UK/Switzerland there is no extra pop-up: collection runs only while
## the player's UMP choice includes TCF purpose 1, and the consent types are left
## as UMP wrote them to Firebase (never granted by this code). Not answered / 12
## or under / prefer not to say / other teens: events dropped, never queued. No
## pop-up anywhere; the Data Stats switch in settings (on by default) withdraws at
## any time. No reward is ever tied to turning statistics or consent on. While such a player's UMP answer is pending, events wait in a short
## queue that is sent only if the answer allows collection (dropped otherwise, or
## after PENDING_WAIT seconds). Withdrawing consent (privacy options) or switching
## Data Stats off stops collection at once: no events afterwards. On the bridge,
## consent is always set before collection is turned on, and collection is turned
## off before consent is withdrawn.
##
## Events (studio baseline 34–35: GA4 names; ≤ 40 characters, ≤ 25 parameters,
## strings ≤ 100; parameters meant as GA dimensions are strings, true/false "1"/"0"):
##   app_ready {seconds}                                 first menu shown
##   screen_view {screen_name, screen_class}             menu pages and the battle (same-page redraws not logged)
##   level_start {level_name, mode}                      a run begins (level_name "M1_D0": map 1, difficulty 0)
##   level_up {level, character}                         in-run level
##   level_end {level_name, success "1"/"0", result won/died/quit, seconds, level, kills, crystals, mode}
##   earn_virtual_currency {virtual_currency_name, value, source}   crystals from a run / an ad
##   ad_offer {placement, available "1"/"0"}             a rewarded entry should appear (available: it can be used now)
##   rewarded_ad_complete {placement}                    the ad was watched to the reward
##   rewarded_ad_skipped {placement}                     closed before the reward
##   reward_granted {placement}                          the game actually applied the reward
##   ad_load_fail {format, code}                         rewarded / show / consent; once per format and code per launch
##   (ad_impression with revenue is logged by the SDK itself once AdMob is linked; never by hand)

const BRIDGE := "HordeFirebase"
const PREVIEW_LOG := "user://analytics_preview.log"
const PENDING_WAIT := 20.0
const QUEUE_MAX := 100
const RECENT_MAX := 200

static var inst: Analytics = null

var mode := "none"
var bridge: Object = null
var player_on := true            # settings switch "Data Stats" (withdraw at any time)
var elig_mode := "none"          # Eligibility.mode: none / teen / adult
var status := {}                 # UMP's last answer
var stats := {"collect": false}  # Eligibility.statistics(elig_mode, status)
var pending := false             # eligible player, UMP answer not in yet
var pending_t := 0.0
var queue: Array = []
var recent: Array = []           # events actually sent (tests, preview)
var calls: Array = []            # bridge calls in order (tests): ["consent", …] / ["collect", bool]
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
	inst = a
	parent.add_child(a)
	return a

static func _pick_mode() -> String:
	if Engine.has_singleton(BRIDGE):
		return "firebase"
	if OS.is_debug_build() and not OS.has_feature("mobile") and DisplayServer.get_name() != "headless":
		return "preview"
	return "none"

func _ready() -> void:
	_push()   # make sure the bridge matches "off" from the start

func _exit_tree() -> void:
	if inst == self:
		inst = null

func _process(delta: float) -> void:
	if not pending:
		return
	pending_t -= delta
	if pending_t <= 0.0:
		pending = false
		queue.clear()

## Logs one event (dropped unless this player is counted right now).
static func event(ev: String, params := {}) -> void:
	if inst != null:
		inst._log(ev, params)

## The player's switch in settings.
static func set_player_enabled(on: bool) -> void:
	if inst != null:
		inst.player_on = on
		inst._apply()

## Ads: the player's mode is known and UMP will answer (android) — queue meanwhile.
func set_pending() -> void:
	pending = true
	pending_t = PENDING_WAIT

## Ads: the player's mode and UMP's answer ({"consent","gdpr","purposes",…}).
func set_eligibility(m: String, st: Dictionary) -> void:
	elig_mode = m
	status = st
	pending = false
	_apply()

func collecting() -> bool:
	return bool(stats.get("collect", false))

func _apply() -> void:
	var s := Eligibility.statistics(elig_mode, status)
	if not player_on:
		s.collect = false
	stats = s
	_push()
	if collecting():
		var q := queue
		queue = []
		for e in q:
			_send(e[0], e[1])
	else:
		queue.clear()

func _push() -> void:
	var on := collecting()
	if on:
		var c := [int(stats.analytics), int(stats.ad_storage), int(stats.ad_user_data), int(stats.ad_personalization)]
		calls.append(["consent"] + c)
		calls.append(["collect", true])
		if mode == "firebase":
			bridge.setConsent(c[0], c[1], c[2], c[3])
			bridge.setCollection(true)
	else:
		# withdrawal: collection off first, then every type denied
		calls.append(["collect", false])
		calls.append(["consent", 0, 0, 0, 0])
		if mode == "firebase":
			bridge.setCollection(false)
			bridge.setConsent(0, 0, 0, 0)

func _log(ev: String, params: Dictionary) -> void:
	if not collecting() and not pending:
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
	if not collecting():
		if queue.size() < QUEUE_MAX:
			queue.append([ev, clean])
		return
	_send(ev, clean)

func _send(ev: String, params: Dictionary) -> void:
	recent.append([ev, params])
	if recent.size() > RECENT_MAX:
		recent.pop_front()
	match mode:
		"firebase":
			bridge.logEvent(ev, JSON.stringify(params))
		"preview":
			var f := FileAccess.open(PREVIEW_LOG, FileAccess.READ_WRITE if FileAccess.file_exists(PREVIEW_LOG) else FileAccess.WRITE)
			if f != null:
				f.seek_end()
				f.store_line("%s\t%s\t%s" % [Time.get_datetime_string_from_system(), ev, JSON.stringify(params)])
