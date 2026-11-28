package com.hordeburst.bridge;

import android.app.Activity;
import android.content.Context;
import android.content.SharedPreferences;

import androidx.annotation.NonNull;

import com.google.android.gms.ads.AdError;
import com.google.android.gms.ads.AdRequest;
import com.google.android.gms.ads.AdValue;
import com.google.android.gms.ads.FullScreenContentCallback;
import com.google.android.gms.ads.LoadAdError;
import com.google.android.gms.ads.MobileAds;
import com.google.android.gms.ads.rewarded.RewardedAd;
import com.google.android.gms.ads.rewarded.RewardedAdLoadCallback;
import com.google.android.ump.ConsentDebugSettings;
import com.google.android.ump.ConsentInformation;
import com.google.android.ump.ConsentRequestParameters;
import com.google.android.ump.UserMessagingPlatform;

import org.godotengine.godot.Godot;
import org.godotengine.godot.plugin.GodotPlugin;
import org.godotengine.godot.plugin.SignalInfo;
import org.godotengine.godot.plugin.UsedByGodot;

import java.util.HashSet;
import java.util.Set;

/**
 * HordeBurst's rewarded ads: Google Mobile Ads (play-services-ads) and the
 * User Messaging Platform, compiled into the Gradle build by
 * tools/android/build_android.ps1 and registered as the Godot v2 plugin
 * "HordeAds" (scripts/services/ads.gd drives it). Only what the game uses:
 * gathering consent (UMP shows its form only where the law requires it),
 * the privacy options form, starting the SDK once ads may be requested,
 * and one rewarded ad at a time. Results come back as signals; Google's
 * calls run on the UI thread.
 */
public class HordeAds extends GodotPlugin {
	private volatile RewardedAd rewarded;
	private volatile String rewardedUnit = "";
	private int shows;
	private boolean started;

	public HordeAds(Godot godot) {
		super(godot);
	}

	@NonNull
	@Override
	public String getPluginName() {
		return "HordeAds";
	}

	@NonNull
	@Override
	public Set<SignalInfo> getPluginSignals() {
		Set<SignalInfo> signals = new HashSet<>();
		for (String name : new String[] {"ump_done", "privacy_form_closed", "ads_ready", "rewarded_loaded",
				"rewarded_failed", "rewarded_event", "ad_paid"}) {
			signals.add(new SignalInfo(name, String.class));
		}
		return signals;
	}

	private ConsentInformation consent(Context context) {
		return UserMessagingPlatform.getConsentInformation(context);
	}

	private void onUi(Runnable step, String signal) {
		Activity activity = getActivity();
		if (activity == null) {
			emitSignal(signal, "failed no_activity");
			return;
		}
		activity.runOnUiThread(() -> {
			try {
				step.run();
			} catch (Throwable e) {
				emitSignal(signal, "failed " + e.getClass().getSimpleName());
			}
		});
	}

	// ------------------------------------------------------------ consent (UMP)

	/**
	 * Asks UMP for this start's consent status and, where a form is required
	 * (EEA, UK, Switzerland, regulated US states), shows it. ump_done carries
	 * "ok" or "failed <code>"; umpStatus() then has the outcome. debugGeography
	 * 0 is the real location; QA builds pass a debug region and this device's
	 * hashed id (UMP logs it).
	 */
	@UsedByGodot
	public void umpGather(final int debugGeography, final String testDeviceHash) {
		onUi(() -> {
			Activity activity = getActivity();
			ConsentRequestParameters.Builder builder = new ConsentRequestParameters.Builder();
			if (debugGeography != 0) {
				ConsentDebugSettings.Builder debug = new ConsentDebugSettings.Builder(activity).setDebugGeography(debugGeography);
				if (testDeviceHash != null && !testDeviceHash.isEmpty()) {
					debug.addTestDeviceHashedId(testDeviceHash);
				}
				builder.setConsentDebugSettings(debug.build());
			}
			consent(activity).requestConsentInfoUpdate(activity, builder.build(),
					() -> UserMessagingPlatform.loadAndShowConsentFormIfRequired(activity,
							error -> emitSignal("ump_done", error == null ? "ok" : "failed form " + error.getErrorCode())),
					error -> emitSignal("ump_done", "failed update " + error.getErrorCode()));
		}, "ump_done");
	}

	/**
	 * {"consent":n,"privacy":n,"can_request":b,"gdpr":n,"purposes":"0101…"}:
	 * UMP's consent status (0 unknown, 1 not required, 2 required, 3 obtained),
	 * whether privacy options must be offered (0 unknown, 1 no, 2 yes), whether
	 * ads may be requested, and from the IAB TCF strings UMP stores whether
	 * GDPR applies here (1, 0, -1 unknown) and the per-purpose consents.
	 */
	@UsedByGodot
	public String umpStatus() {
		Activity activity = getActivity();
		if (activity == null) {
			return "{}";
		}
		try {
			Context context = activity.getApplicationContext();
			ConsentInformation info = consent(context);
			SharedPreferences tcf = context.getSharedPreferences(context.getPackageName() + "_preferences", Context.MODE_PRIVATE);
			Object gdpr = tcf.getAll().get("IABTCF_gdprApplies");
			String purposes = tcf.getString("IABTCF_PurposeConsents", "");
			if (purposes == null || !purposes.matches("[01]*")) {
				purposes = "";
			}
			return "{\"consent\":" + info.getConsentStatus() + ",\"privacy\":" + info.getPrivacyOptionsRequirementStatus().ordinal()
					+ ",\"can_request\":" + info.canRequestAds() + ",\"gdpr\":" + (gdpr instanceof Integer ? gdpr : -1)
					+ ",\"purposes\":\"" + purposes + "\"}";
		} catch (Throwable e) {
			return "{\"error\":\"" + e.getClass().getSimpleName() + "\"}";
		}
	}

	@UsedByGodot
	public void umpShowPrivacyOptions() {
		onUi(() -> UserMessagingPlatform.showPrivacyOptionsForm(getActivity(),
				error -> emitSignal("privacy_form_closed", error == null ? "ok" : "failed " + error.getErrorCode())), "privacy_form_closed");
	}

	/** QA only: forget the stored consent so the next start asks again. */
	@UsedByGodot
	public void umpReset() {
		Activity activity = getActivity();
		if (activity != null) {
			consent(activity).reset();
		}
	}

	// ------------------------------------------------------------ ads

	/** Starts the SDK once (on a background thread, as Google recommends); ads_ready follows. */
	@UsedByGodot
	public void adsInitialize() {
		final Activity activity = getActivity();
		if (activity == null) {
			emitSignal("ads_ready", "failed no_activity");
			return;
		}
		if (started) {
			emitSignal("ads_ready", "ok");
			return;
		}
		started = true;
		final Context context = activity.getApplicationContext();
		new Thread(() -> {
			try {
				MobileAds.initialize(context, status -> emitSignal("ads_ready", "ok"));
			} catch (Throwable e) {
				started = false;
				emitSignal("ads_ready", "failed " + e.getClass().getSimpleName());
			}
		}).start();
	}

	@UsedByGodot
	public void rewardedLoad(final String adUnit) {
		rewardedUnit = adUnit;
		onUi(() -> RewardedAd.load(getActivity(), adUnit, new AdRequest.Builder().build(), new RewardedAdLoadCallback() {
			@Override
			public void onAdLoaded(@NonNull RewardedAd ad) {
				ad.setOnPaidEventListener((AdValue value) -> emitSignal("ad_paid",
						value.getValueMicros() + " " + value.getCurrencyCode() + " " + value.getPrecisionType()));
				rewarded = ad;
				emitSignal("rewarded_loaded", "ok");
			}

			@Override
			public void onAdFailedToLoad(@NonNull LoadAdError error) {
				emitSignal("rewarded_failed", String.valueOf(error.getCode()));
			}
		}), "rewarded_failed");
	}

	@UsedByGodot
	public boolean rewardedReady() {
		return rewarded != null;
	}

	/**
	 * Shows the loaded ad and returns this showing's number; rewarded_event
	 * reports "<number> shown", "<number> earned", "<number> closed" or
	 * "<number> show_failed <code>", so a late event from an earlier ad never
	 * settles a later one. "closed" or "show_failed" always ends a showing.
	 */
	@UsedByGodot
	public int rewardedShow() {
		final int number = ++shows;
		final String tag = number + " ";
		onUi(() -> {
			RewardedAd ad = rewarded;
			rewarded = null;
			if (ad == null) {
				emitSignal("rewarded_event", tag + "show_failed none");
				return;
			}
			ad.setFullScreenContentCallback(new FullScreenContentCallback() {
				@Override
				public void onAdShowedFullScreenContent() {
					emitSignal("rewarded_event", tag + "shown");
				}

				@Override
				public void onAdDismissedFullScreenContent() {
					emitSignal("rewarded_event", tag + "closed");
				}

				@Override
				public void onAdFailedToShowFullScreenContent(@NonNull AdError error) {
					emitSignal("rewarded_event", tag + "show_failed " + error.getCode());
				}
			});
			ad.show(getActivity(), item -> emitSignal("rewarded_event", tag + "earned"));
		}, "rewarded_event");
		return number;
	}

	/** QA builds: Google's Ad Inspector. */
	@UsedByGodot
	public void openAdInspector() {
		Activity activity = getActivity();
		if (activity != null) {
			activity.runOnUiThread(() -> MobileAds.openAdInspector(activity, error -> { }));
		}
	}
}
