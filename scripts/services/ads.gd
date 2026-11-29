class_name Ads
extends Node
## Rewarded ads (the only ad format in HordeBurst). Placements:
##   revive           once per run: back at full health when the mage falls
##   double_crystals  on the results page: this run's crystals ×2
##   reroll           after the free rerolls are used: up to 3 per run
## Caps per run and per day live in data/ad_placements.json (studio baseline 9);
## the day counts are kept in user://ad_caps.json (local calendar day).
## main.gd creates the one instance (Ads.inst) and passes the age answer
## (configure); the game calls the static Ads.available(placement) /
## Ads.can_show(placement) / Ads.show_rewarded() / Ads.granted(), which answer
## "no" without an instance.
##
## Backends:
##   android  Google Mobile Ads + UMP through android_bridge/.../HordeAds.java
##            (built in by tools/android/build_android.ps1)
##   preview  debug builds on desktop (the Windows test build): a test-ad screen
##            that grants the reward after PREVIEW_SECONDS, or none if closed early;
##            the same age rules (the region is --region=<cc>, unknown by default)
##   none     anything else: no ad buttons anywhere
##
## Studio rules (game-studio-pipeline 07): nothing of the ads SDK runs before the
## age answer (the build removes MobileAdsInitProvider). Eligibility.mode decides
## from the answer and, for teens, the SIM/network region: "none" → UMP is never
## asked, the SDK never starts, no ad buttons, no statistics. "teen"/"adult" →
## UMP gathers consent (its form appears only where the law requires it), the
## answer goes to Analytics, and only when Eligibility.ads_allowed is the request
## configuration set (teens CHILD + G, adults T; the bridge reads it back before
## starting and before every load), the SDK started and one rewarded ad loaded
## ahead. Coming back to the game re-reads the region; losing eligibility or
## withdrawing consent drops the loaded ad. A failed load, and a failed UMP
## request with no stored answer, are retried after 15 s, doubling up to 5 min,
## reset on success (baseline 32); a new ad is loaded after each showing. Rewards are granted only on
## the SDK's earned event, once per showing. Ad unit: data/ads.json "rewarded"
## (written by the store build only); empty means Google's test unit.

signal changed                   # can_show(), available() or the privacy-options requirement may have changed

const BRIDGE := "HordeAds"
const CONFIG := "res://data/ads.json"
const PLACEMENTS := "res://data/ad_placements.json"
const TEST_REWARDED := "ca-app-pub-3940256099942544/5224354917"
const PREVIEW_SECONDS := 1.5

static var inst: Ads = null

var backend := "none"
var bridge: Object = null
var unit := TEST_REWARDED
var cfg := {}
var rules := {}
var band := ""                   # the age answer (profile "age")
var preview_country := ""        # desktop preview: --region=<cc>
var elig := "none"               # Eligibility.mode
var country := ""
var ump_status := {}
var ump_asked := false
var allowed := false             # Eligibility.ads_allowed(ump_status)
var sdk_ready := false
var loading := false
var loaded := false
var privacy_required := false
var retry_t := -1.0
var retry_delay := 15.0
var ump_retry_t := -1.0
var ump_delay := 15.0
var places := {}                 # data/ad_placements.json
var caps_path := "user://ad_caps.json"
var caps := {"day": "", "counts": {}}
var _fail_seen := {}             # ad_load_fail: once per format and code per launch
var showing := {}                # {n, placement, done, earned}
var shows := 0
var log_lines: Array = []        # QA log (no ids), also printed
## preview_auto: tests settle a preview ad on the next frame with this result, no overlay.
var preview_auto := false
var preview_result := true
var _overlay: CanvasLayer = null

## Creates the instance under `parent`. force_backend "" picks by platform.
static func setup(parent: Node, force_backend := "") -> Ads:
	var a := Ads.new()
	a.name = "Ads"
	a.backend = force_backend if force_backend != "" else _pick_backend()
	a._load_config()     # 规则表要在 configure 之前就绪(不能等 _ready:0.4.1 英国青少年被判成 none)
	inst = a
	parent.add_child(a)
	return a

static func _pick_backend() -> String:
	if Engine.has_singleton(BRIDGE):
		return "android"
	if OS.is_debug_build() and not OS.has_feature("mobile") and DisplayServer.get_name() != "headless":
		return "preview"
	return "none"

func _load_config() -> void:
	rules = Eligibility.load_rules()
	var c = JSON.parse_string(FileAccess.get_file_as_string(CONFIG)) if FileAccess.file_exists(CONFIG) else null
	cfg = c if c is Dictionary else {}
	if String(cfg.get("rewarded", "")) != "":
		unit = String(cfg.rewarded)
	var pl = JSON.parse_string(FileAccess.get_file_as_string(PLACEMENTS)) if FileAccess.file_exists(PLACEMENTS) else null
	places = pl if pl is Dictionary else {}
	retry_delay = _retry_first()
	ump_delay = _retry_first()
	load_caps()

func _retry_first() -> float:
	return float(places.get("retry", {}).get("first_seconds", 15))

func _retry_next(d: float) -> float:
	return minf(d * 2.0, float(places.get("retry", {}).get("max_seconds", 300)))

## Day counts (tests point caps_path elsewhere and call this again).
func load_caps() -> void:
	var v = JSON.parse_string(FileAccess.get_file_as_string(caps_path)) if FileAccess.file_exists(caps_path) else null
	caps = v if v is Dictionary and v.has("counts") else {"day": "", "counts": {}}
	_roll_day()

func _roll_day() -> void:
	var today := Time.get_date_string_from_system()
	if String(caps.get("day", "")) != today:
		caps = {"day": today, "counts": {}}

func _save_caps() -> void:
	var f := FileAccess.open(caps_path, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(caps))

func _ready() -> void:
	if backend != "android":
		return
	bridge = Engine.get_singleton(BRIDGE)
	if bridge == null:
		backend = "none"
		return
	bridge.connect("ump_done", _on_ump_done)
	bridge.connect("privacy_form_closed", _on_privacy_closed)
	bridge.connect("ads_ready", _on_ads_ready)
	bridge.connect("rewarded_loaded", _on_loaded)
	bridge.connect("rewarded_failed", _on_failed)
	bridge.connect("rewarded_event", _on_event)
	_qa("ADS launch init_provider_present=%s" % bool(bridge.initProviderPresent()))
	if band != "":
		_evaluate()

func _exit_tree() -> void:
	if inst == self:
		inst = null

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_RESUMED and band != "":
		_evaluate()

func _process(delta: float) -> void:
	if retry_t > 0.0:
		retry_t -= delta
		if retry_t <= 0.0:
			retry_t = -1.0
			_load()
	if ump_retry_t > 0.0:
		ump_retry_t -= delta
		if ump_retry_t <= 0.0:
			ump_retry_t = -1.0
			ump_asked = false
			_evaluate()

func _qa(line: String) -> void:
	log_lines.append(line)
	if OS.has_feature("qa") or OS.is_debug_build():
		print(line)

# ------------------------------------------------------------------ public

## This player may get ads at all (eligible age/region in a build with ads).
static func eligible() -> bool:
	return inst != null and inst.backend != "none" and inst.elig != "none"

## Ads can appear for this player in this build (show the placement's button, maybe
## disabled while loading); with a placement, also under its daily cap.
static func available(placement := "") -> bool:
	if not eligible():
		return false
	if placement != "" and left_today(placement) <= 0:
		return false
	return inst.backend == "preview" or (inst.allowed and inst.sdk_ready)

## An ad can be shown right now (for this placement, under its daily cap).
static func can_show(placement := "") -> bool:
	if not available(placement) or not inst.showing.is_empty():
		return false
	return inst.backend == "preview" or inst.loaded

## Shows a rewarded ad; done(earned: bool) is called once it closes.
## Returns false (done is not called) when no ad can be shown now.
static func show_rewarded(placement: String, done: Callable) -> bool:
	if not can_show(placement):
		return false
	inst._show(placement, done)
	return true

## Per-run cap from data/ad_placements.json (0 without an instance).
static func per_run(placement: String) -> int:
	if inst == null:
		return 0
	return int(inst.places.get("placements", {}).get(placement, {}).get("per_run", 0))

## Showings left today for this placement.
static func left_today(placement: String) -> int:
	if inst == null:
		return 0
	inst._roll_day()
	var cap := int(inst.places.get("placements", {}).get(placement, {}).get("per_day", 0))
	return maxi(0, cap - int(inst.caps.counts.get(placement, 0)))

## A rewarded entry should appear now (logged whether or not an ad is ready, so
## missed chances show up in the funnel). Nothing for players who get no ads.
static func offered(placement: String) -> void:
	if eligible():
		Analytics.event("ad_offer", {"placement": placement, "available": "1" if can_show(placement) else "0"})

## The game applied the reward (after done(true)): counts toward the daily cap.
static func granted(placement: String) -> void:
	if inst != null:
		inst._roll_day()
		inst.caps.counts[placement] = int(inst.caps.counts.get(placement, 0)) + 1
		inst._save_caps()
	Analytics.event("reward_granted", {"placement": placement})

func _load_fail(format: String, code: String) -> void:
	var key := format + ":" + code
	if _fail_seen.has(key):
		return
	_fail_seen[key] = true
	Analytics.event("ad_load_fail", {"format": format, "code": code})

## UMP says this player must be able to reopen the consent choices (settings button).
static func privacy_options_required() -> bool:
	return inst != null and inst.backend == "android" and inst.elig != "none" and inst.privacy_required

static func show_privacy_options() -> void:
	if privacy_options_required():
		inst.bridge.umpShowPrivacyOptions()

## The age answer ("" not answered, or one of Eligibility.BANDS). Called at start and when answered.
func configure(age_band: String) -> void:
	band = age_band
	_evaluate()

# ------------------------------------------------------------------ eligibility and consent

func _evaluate() -> void:
	if backend == "android" and bridge == null:
		return            # _ready 还没接上桥:_ready 末尾会再判定一次
	var why := ""
	if backend == "android":
		var sig = JSON.parse_string(String(bridge.regionSignals()))
		var r := Eligibility.region(sig if sig is Dictionary else {})
		country = r.country
		why = r.why
	else:
		country = preview_country
		why = "preview"
	var m := Eligibility.mode(band, country, rules)
	_qa("AGE eligibility band=%s region=%s mode=%s" % [band if band != "" else "none", why, m])
	if m == "none":
		elig = m
		_drop("ineligible")
		if Analytics.inst != null:
			Analytics.inst.set_eligibility("none", {})
		changed.emit()
		return
	elig = m
	match backend:
		"preview":
			allowed = true
			if Analytics.inst != null:
				Analytics.inst.set_eligibility(m, {"consent": 1, "gdpr": 0, "can_request": true})
			changed.emit()
		"android":
			if not ump_asked:
				ump_asked = true
				if Analytics.inst != null:
					Analytics.inst.set_pending()
				var ac := Eligibility.ad_config(m, band, country, rules)
				var geo := 0
				var dev := ""
				if OS.has_feature("qa"):
					geo = int(cfg.get("qa_debug_geography", 0))
					dev = String(cfg.get("qa_test_device", ""))
				_qa("UMP refresh under_age=%s" % ac.under_age)
				bridge.umpGather(bool(ac.under_age), geo, dev)
			else:
				_on_ump_done("ok")

func _on_ump_done(result: String) -> void:
	var st = JSON.parse_string(String(bridge.umpStatus()))
	ump_status = st if st is Dictionary else {}
	privacy_required = int(ump_status.get("privacy", 0)) == 2
	allowed = elig != "none" and Eligibility.ads_allowed(ump_status)
	_qa("UMP status result=%s consent=%d gdpr=%d allowed=%s" % [result, int(ump_status.get("consent", 0)), int(ump_status.get("gdpr", -1)), allowed])
	if result.begins_with("failed"):
		_load_fail("consent", result.get_slice(" ", result.get_slice_count(" ") - 1))
		if int(ump_status.get("consent", 0)) == 0 and elig != "none":
			ump_retry_t = ump_delay          # no stored answer: ask UMP again later
			ump_delay = _retry_next(ump_delay)
	else:
		ump_delay = _retry_first()
	if Analytics.inst != null:
		Analytics.inst.set_eligibility(elig, ump_status)
	if not allowed:
		_drop("ads_paused")
	elif not sdk_ready:
		var ac := Eligibility.ad_config(elig, band, country, rules)
		_qa("ADS config_set treatment=%s rating=%s" % [ac.treatment if ac.treatment != "" else "none", ac.max_rating])
		bridge.adsInitialize(String(ac.treatment), String(ac.max_rating))
	else:
		_load()
	changed.emit()

func _on_privacy_closed(_result: String) -> void:
	_on_ump_done("privacy_options")

func _on_ads_ready(result: String) -> void:
	_qa("ADS sdk_ready " + result)
	if result != "ok":
		return
	sdk_ready = true
	_load()
	changed.emit()

## Lost eligibility or consent: forget the loaded ad, load nothing.
func _drop(why: String) -> void:
	if loaded or loading:
		_qa("ADS dropped " + why)
	allowed = false
	loaded = false
	loading = false
	retry_t = -1.0
	if backend == "android" and bridge != null:
		bridge.rewardedDiscard()

func _load() -> void:
	if backend != "android" or elig == "none" or not allowed or not sdk_ready or loading or loaded or not showing.is_empty():
		return
	loading = true
	bridge.rewardedLoad(unit)

func _on_loaded(_r: String) -> void:
	loading = false
	retry_delay = _retry_first()
	if elig == "none" or not allowed:
		bridge.rewardedDiscard()
		return
	loaded = true
	changed.emit()

func _on_failed(code: String) -> void:
	loading = false
	loaded = false
	retry_t = retry_delay
	retry_delay = _retry_next(retry_delay)
	_qa("ADS load_failed %s retry_in=%d" % [code, int(retry_t)])
	_load_fail("rewarded", code)

# ------------------------------------------------------------------ showing

func _show(placement: String, done: Callable) -> void:
	shows += 1
	showing = {"n": shows, "placement": placement, "done": done, "earned": false}
	changed.emit()
	match backend:
		"android":
			loaded = false
			showing.n = int(bridge.rewardedShow())
		"preview":
			if preview_auto:
				_settle_later.call_deferred(showing.n, preview_result)
			else:
				_preview_overlay(showing.n)

func _on_event(ev: String) -> void:
	var parts := ev.split(" ")
	if parts.size() < 2 or showing.is_empty() or int(parts[0]) != int(showing.n):
		return
	match parts[1]:
		"shown":
			_qa("ADS shown placement=" + String(showing.placement))
		"earned":
			showing.earned = true
		"closed":
			_finish("")
		"show_failed":
			_finish(parts[2] if parts.size() > 2 else "?")

func _settle_later(n: int, earned: bool) -> void:
	if showing.is_empty() or int(showing.n) != n:
		return
	showing.earned = earned
	_finish("")

func _finish(fail: String) -> void:
	var s := showing
	showing = {}
	var earned: bool = bool(s.earned) and fail == ""
	var result := "failed" if fail != "" else ("earned" if earned else "cancelled")
	_qa("ADS closed placement=%s result=%s" % [s.placement, result])
	match result:
		"earned":
			Analytics.event("rewarded_ad_complete", {"placement": s.placement})
		"cancelled":
			Analytics.event("rewarded_ad_skipped", {"placement": s.placement})
		_:
			_load_fail("show", fail)
	_load()
	changed.emit()
	var cb: Callable = s.done
	cb.call(earned)

## Desktop preview: a plain test-ad screen (never shipped: debug builds only, English only).
func _preview_overlay(n: int) -> void:
	_overlay = CanvasLayer.new()
	_overlay.layer = 100
	add_child(_overlay)
	var bg := ColorRect.new()
	bg.color = Color(0.05, 0.05, 0.08, 0.96)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_STOP
	_overlay.add_child(bg)
	var box := VBoxContainer.new()
	box.set_anchors_preset(Control.PRESET_CENTER)
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_theme_constant_override("separation", 24)
	bg.add_child(box)
	box.add_child(UIKit.label("TEST AD · desktop preview\n%s" % showing.placement, 34))
	var claim := UIKit.button("Reward in %.1f s" % PREVIEW_SECONDS, 28, UIKit.EDGE, Vector2(420, 64))
	claim.disabled = true
	box.add_child(claim)
	var skip := UIKit.button("Close without reward", 24, UIKit.EDGE, Vector2(420, 56))
	box.add_child(skip)
	box.position -= box.get_combined_minimum_size() / 2.0
	var close := func(earned: bool):
		if is_instance_valid(_overlay):
			_overlay.queue_free()
		_overlay = null
		_settle_later(n, earned)
	claim.pressed.connect(close.bind(true))
	skip.pressed.connect(close.bind(false))
	get_tree().create_timer(PREVIEW_SECONDS).timeout.connect(func():
		if is_instance_valid(claim):
			claim.disabled = false
			claim.text = "Claim reward")
