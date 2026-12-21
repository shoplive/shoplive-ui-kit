package cloud.shoplive.uikit.sample

import android.content.Context
import cloud.shoplive.core.publicsurface.Shoplive
import cloud.shoplive.core.publicsurface.ShopliveConfiguration
import cloud.shoplive.core.publicsurface.ShopliveError
import cloud.shoplive.core.publicsurface.ShopliveUser
import cloud.shoplive.player.ShopliveCampaignListCallback
import cloud.shoplive.player.ShopliveCampaignListItem
import cloud.shoplive.player.ShopliveCampaignListRequest
import cloud.shoplive.player.ShopliveCampaignListResponse
import cloud.shoplive.player.ShoplivePlayerAPI

/** Stores the access key typed in Settings. Nothing is committed to the repository. */
object Sample {
    private const val PREFS = "shoplive.sample"
    private const val KEY = "accessKey"

    fun accessKey(context: Context): String? =
        System.getenv("SHOPLIVE_ACCESS_KEY")
            ?: context.getSharedPreferences(PREFS, Context.MODE_PRIVATE).getString(KEY, null)

    fun save(context: Context, accessKey: String) {
        context.getSharedPreferences(PREFS, Context.MODE_PRIVATE).edit().putString(KEY, accessKey).apply()
    }

    /** Initializes the Shoplive SDK when a key exists. Returns false when there is no key. */
    fun initializeSdk(context: Context): Boolean {
        val key = accessKey(context)?.takeIf { it.isNotEmpty() } ?: return false
        Shoplive.initialize(context.applicationContext, ShopliveConfiguration(accessKey = key))
        Shoplive.setUser(ShopliveUser.Guest)
        return true
    }

    /** Loads campaigns for screens that need a campaign (card, preview, floating). */
    fun loadCampaigns(
        size: Int = 10,
        onResult: (list: List<ShopliveCampaignListItem>?, error: ShopliveError?) -> Unit,
    ) {
        val request = ShopliveCampaignListRequest(
            ShopliveCampaignListRequest.MIN_PAGE, size,
            listOf(ShopliveCampaignListRequest.Status.ONAIR, ShopliveCampaignListRequest.Status.CLOSED))
        ShoplivePlayerAPI.getCampaigns(request, object : ShopliveCampaignListCallback {
            override fun onSuccess(response: ShopliveCampaignListResponse) = onResult(response.campaigns, null)
            override fun onFailure(error: ShopliveError) = onResult(null, error)
        })
    }
}
