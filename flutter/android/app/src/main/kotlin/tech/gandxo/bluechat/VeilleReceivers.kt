package tech.gandxo.bluechat

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent

/** Reprise de la veille après un redémarrage du téléphone. */
class VeilleBootReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action != Intent.ACTION_BOOT_COMPLETED &&
            intent.action != "android.intent.action.QUICKBOOT_POWERON"
        ) {
            return
        }
        // Rien ne démarre si la personne n'a pas activé « Recevoir app fermée ».
        if (!VeilleService.prefs(context).getBoolean(VeilleService.BOOT, false)) return
        VeilleService.ensure(context)
    }
}

/** Fin de la pause temporaire. */
class VeilleAlarmReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action != VeilleService.ACTION_ALARM) return
        VeilleService.endPause(context)
        VeilleService.ensure(context)
    }
}

/** Le téléphone est branché : la veille reprend après un arrêt batterie. */
class VeillePowerReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action != Intent.ACTION_POWER_CONNECTED) return
        val prefs = VeilleService.prefs(context)
        if (!prefs.getBoolean(VeilleService.LOW_BATTERY, false)) return
        prefs.edit().putBoolean(VeilleService.LOW_BATTERY, false).apply()
        VeilleService.ensure(context)
    }
}
