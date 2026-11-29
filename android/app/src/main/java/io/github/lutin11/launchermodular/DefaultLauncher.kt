package io.github.lutin11.launchermodular

import android.app.Activity
import android.app.role.RoleManager
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.provider.Settings
import android.widget.Toast
import androidx.annotation.RequiresApi

fun isDefaultLauncher(context: Context): Boolean {
    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
        val roleManager = context.getSystemService(RoleManager::class.java)
        if (roleManager?.isRoleAvailable(RoleManager.ROLE_HOME) == true)
            return roleManager.isRoleHeld(RoleManager.ROLE_HOME)
    }
    val intent = Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_HOME)
    val resolved = context.packageManager.resolveActivity(
        intent,
        PackageManager.MATCH_DEFAULT_ONLY
    )
    return resolved?.activityInfo?.packageName == context.packageName
}

fun requestDefaultLauncher(context: Context) {
    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
        if (requestHomeRole(context))
            return
    }

    val homeSettings = Intent(Settings.ACTION_HOME_SETTINGS)
    if (context.launchSafely(homeSettings))
        return

    val appSettings = Intent(
        Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
        Uri.parse("package:${context.packageName}")
    )
    if (context.launchSafely(appSettings))
        return

    Toast.makeText(
        context,
        context.getString(R.string.default_launcher_failed),
        Toast.LENGTH_SHORT
    ).show()
}

@RequiresApi(Build.VERSION_CODES.Q)
private fun requestHomeRole(context: Context): Boolean {
    val roleManager = context.getSystemService(RoleManager::class.java) ?: return false
    if (!roleManager.isRoleAvailable(RoleManager.ROLE_HOME) ||
        roleManager.isRoleHeld(RoleManager.ROLE_HOME)
    ) {
        return false
    }
    return context.launchSafely(
        roleManager.createRequestRoleIntent(RoleManager.ROLE_HOME)
    )
}

private fun Context.launchSafely(intent: Intent): Boolean = try {
    if (this !is Activity)
        intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
    startActivity(intent)
    true
} catch (error: Exception) {
    false
}
