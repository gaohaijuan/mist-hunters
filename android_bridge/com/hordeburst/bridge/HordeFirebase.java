package com.hordeburst.bridge;

import android.app.Activity;
import android.content.Context;
import android.os.Bundle;

import androidx.annotation.NonNull;

import com.google.firebase.FirebaseApp;
import com.google.firebase.analytics.FirebaseAnalytics;

import org.godotengine.godot.Godot;
import org.godotengine.godot.plugin.GodotPlugin;
import org.godotengine.godot.plugin.UsedByGodot;
import org.json.JSONObject;

import java.util.EnumMap;
import java.util.Iterator;
import java.util.Map;

/**
 * Google Analytics for Firebase, compiled into the Gradle build by
 * tools/android/build_android.ps1 and registered as the Godot v2 plugin
 * "HordeFirebase" (scripts/services/analytics.gd drives it). The build
 * turns collection off and every consent type to denied in the manifest;
 * the game turns collection on and sets consent once UMP has answered and
 * the player has not switched statistics off. Without the Firebase config
 * (google-services values) in the build, available() is false and every
 * call does nothing.
 */
public class HordeFirebase extends GodotPlugin {
	private FirebaseAnalytics analytics;

	public HordeFirebase(Godot godot) {
		super(godot);
	}

	@NonNull
	@Override
	public String getPluginName() {
		return "HordeFirebase";
	}

	private FirebaseAnalytics fa() {
		if (analytics != null) {
			return analytics;
		}
		Activity activity = getActivity();
		if (activity == null) {
			return null;
		}
		try {
			Context context = activity.getApplicationContext();
			if (FirebaseApp.getApps(context).isEmpty()) {
				return null;
			}
			analytics = FirebaseAnalytics.getInstance(context);
		} catch (Throwable e) {
			analytics = null;
		}
		return analytics;
	}

	/** Whether the Firebase app is configured in this build. */
	@UsedByGodot
	public boolean available() {
		return fa() != null;
	}

	@UsedByGodot
	public void setCollection(boolean on) {
		FirebaseAnalytics a = fa();
		if (a != null) {
			a.setAnalyticsCollectionEnabled(on);
		}
	}

	/**
	 * Consent mode v2, one code per type: 1 grants, 0 denies, -1 leaves it as it
	 * is. In the EEA, the UK and Switzerland the game passes -1 for the types UMP
	 * writes to Firebase itself (consent mode enabled in AdMob), so the code never
	 * grants analytics storage there; it may still deny ad signals (teens).
	 */
	@UsedByGodot
	public void setConsent(int analyticsStorage, int adStorage, int adUserData, int adPersonalization) {
		FirebaseAnalytics a = fa();
		if (a == null) {
			return;
		}
		Map<FirebaseAnalytics.ConsentType, FirebaseAnalytics.ConsentStatus> m = new EnumMap<>(FirebaseAnalytics.ConsentType.class);
		put(m, FirebaseAnalytics.ConsentType.ANALYTICS_STORAGE, analyticsStorage);
		put(m, FirebaseAnalytics.ConsentType.AD_STORAGE, adStorage);
		put(m, FirebaseAnalytics.ConsentType.AD_USER_DATA, adUserData);
		put(m, FirebaseAnalytics.ConsentType.AD_PERSONALIZATION, adPersonalization);
		if (!m.isEmpty()) {
			a.setConsent(m);
		}
	}

	private static void put(Map<FirebaseAnalytics.ConsentType, FirebaseAnalytics.ConsentStatus> m, FirebaseAnalytics.ConsentType t, int code) {
		if (code >= 0) {
			m.put(t, status(code == 1));
		}
	}

	private static FirebaseAnalytics.ConsentStatus status(boolean granted) {
		return granted ? FirebaseAnalytics.ConsentStatus.GRANTED : FirebaseAnalytics.ConsentStatus.DENIED;
	}

	/**
	 * Logs one event. paramsJson is a flat JSON object: whole numbers become
	 * long parameters, other numbers double, everything else a string.
	 */
	@UsedByGodot
	public void logEvent(String name, String paramsJson) {
		FirebaseAnalytics a = fa();
		if (a == null) {
			return;
		}
		Bundle b = new Bundle();
		try {
			JSONObject o = new JSONObject(paramsJson == null || paramsJson.isEmpty() ? "{}" : paramsJson);
			Iterator<String> keys = o.keys();
			while (keys.hasNext()) {
				String k = keys.next();
				Object v = o.get(k);
				if (v instanceof Integer || v instanceof Long) {
					b.putLong(k, ((Number) v).longValue());
				} else if (v instanceof Number) {
					double d = ((Number) v).doubleValue();
					if (d == Math.rint(d) && Math.abs(d) < 9e15) {
						b.putLong(k, (long) d);
					} else {
						b.putDouble(k, d);
					}
				} else if (v instanceof Boolean) {
					b.putLong(k, ((Boolean) v) ? 1L : 0L);
				} else {
					b.putString(k, String.valueOf(v));
				}
			}
		} catch (Throwable e) {
			b.putString("param_error", e.getClass().getSimpleName());
		}
		a.logEvent(name, b);
	}

	@UsedByGodot
	public void setUserProperty(String name, String value) {
		FirebaseAnalytics a = fa();
		if (a != null) {
			a.setUserProperty(name, value == null || value.isEmpty() ? null : value);
		}
	}
}
