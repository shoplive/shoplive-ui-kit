# Shoplive UI Kit (iOS · Android)

Open-source template UI classes for the [Shoplive SDK](https://github.com/shoplive/shoplive-sdk-ios).
Use them as-is, or copy the source as a reference for your own UI.

| Platform | Path | Distribution | Shoplive SDK |
| --- | --- | --- | --- |
| iOS (iOS 15+, Xcode 15+) | `Sources/ShopliveUIKit` | Swift Package Manager | [`shoplive-sdk-ios`](https://github.com/shoplive/shoplive-sdk-ios) 3.0.6+ |
| Android (minSdk 23, compileSdk 36, AGP 8.9+) | `android/shoplive-ui-kit` | Maven | [`cloud.shoplive:shoplive-player-sdk`](https://github.com/shoplive/shoplive-sdk-android) 3.0.8 |

## Contents

1. [Components](#components)
2. [Installation](#installation)
3. [Quick start](#quick-start)
4. [Feed view options](#feed-view-options)
5. [Campaign list, carousel and upcoming broadcasts](#campaign-list-carousel-and-upcoming-broadcasts)
6. [Preview player and floating player](#preview-player-and-floating-player)
7. [Catalog app](#catalog-app)
8. [Handling player requests](#handling-player-requests)
9. [Use the source as a sample](#use-the-source-as-a-sample)
10. [Publishing (maintainers)](#publishing-maintainers)
11. [License](#license)

## Components

| Component | iOS | Android | Purpose |
| --- | --- | --- | --- |
| Feed view | `ShopliveFeedView` | `ShopliveFeedView` | Paging feed of campaigns. Vertical or horizontal, infinite or finite. |
| Campaign card | `ShopliveCampaignCardView` | `ShopliveCampaignCardView` | Poster, status badge, title, metrics, schedule, action button. |
| Campaign list | `ShopliveCampaignListView` | `ShopliveCampaignListView` | Grid, single column list or carousel. `Options.upcoming()` for scheduled broadcasts. |
| Preview player | `ShopliveCampaignPreviewView` | `ShopliveCampaignPreviewView` | Muted preview of a campaign. |
| Floating player | `ShopliveFloatingPlayer` | `ShopliveFloatingPlayer` | In-app picture-in-picture player. |

## Installation

You need an access key from Shoplive. The UI Kit pulls the Shoplive SDK in for you.

### iOS — Swift Package Manager

**Xcode:** `File → Add Package Dependencies…`, enter the URL below, choose
`Up to Next Major Version`, and add the `ShopliveUIKit` product to your app target.

```
https://github.com/shoplive/shoplive-ui-kit
```

**Package.swift:**

```swift
dependencies: [
    .package(url: "https://github.com/shoplive/shoplive-ui-kit", from: "1.0.0")
],
targets: [
    .target(name: "YourApp", dependencies: [
        .product(name: "ShopliveUIKit", package: "shoplive-ui-kit")
    ])
]
```

The package depends on `shoplive-sdk-ios`, so `import ShoplivePlayerSDK` works without a second
dependency.

### Android — Maven

Add the two Maven repositories. The first one serves the Shoplive SDK, the second one the UI Kit.

```kotlin
// settings.gradle.kts
dependencyResolutionManagement {
    repositories {
        google()
        mavenCentral()
        maven { url = uri("https://sdk.shoplive.cloud/maven-repo") }
        maven { url = uri("https://raw.githubusercontent.com/shoplive/shoplive-ui-kit/maven-repo") }
    }
}
```

```kotlin
// app/build.gradle.kts
dependencies {
    implementation("cloud.shoplive:shoplive-ui-kit:1.0.0")
}
```

The Shoplive Player SDK comes in through `api`, so you do not declare it yourself.

## Quick start

Initialize the Shoplive SDK once, when the app starts. Then add the feed view and call `reload()`.

### iOS

```swift
import ShoplivePlayerSDK
import ShopliveUIKit

// AppDelegate / App init
Shoplive.initialize(.init(accessKey: "{ACCESS_KEY}"))
Shoplive.setUser(.guest)

// ViewController
final class FeedViewController: UIViewController {
    private let feed = ShopliveFeedView()

    override func viewDidLoad() {
        super.viewDidLoad()
        feed.frame = view.bounds
        feed.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        view.addSubview(feed)

        feed.onPageChanged = { index, page in print(index, page.campaignKey) }
        feed.reload()
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        feed.stopAll()
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        feed.resume()
    }
}
```

SwiftUI: wrap the view with `UIViewRepresentable` and call `reload()` in `makeUIView`.

### Android

```kotlin
// Application.onCreate
Shoplive.initialize(this, ShopliveConfiguration(accessKey = "{ACCESS_KEY}"))
Shoplive.setUser(ShopliveUser.Guest)

// Activity / Fragment
val feed = ShopliveFeedView(this)
feed.onPageChanged = { index, page -> Log.d("feed", "$index ${page.campaignKey}") }
container.addView(feed, ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.MATCH_PARENT)
feed.reload()

override fun onPause() { super.onPause(); feed.stopAll() }
override fun onResume() { super.onResume(); feed.resume() }
```

### Horizontal, finite feed with your own campaigns

```swift
var options = ShopliveFeedView.Options()
options.direction = .horizontal
options.isInfinite = false
options.campaignKeys = ["{CAMPAIGN_KEY_1}", "{CAMPAIGN_KEY_2}"]
let feed = ShopliveFeedView(options: options)
feed.onReachedEnd = { print("last page") }
```

```kotlin
val feed = ShopliveFeedView(
    this,
    ShopliveFeedView.Options(
        direction = ShopliveFeedDirection.HORIZONTAL,
        isInfinite = false,
        campaignKeys = listOf("{CAMPAIGN_KEY_1}", "{CAMPAIGN_KEY_2}"),
    ),
)
feed.onReachedEnd = { Log.d("feed", "last page") }
```

## Feed view options

Only the visible page plays. The next page of campaigns is requested before the user reaches the end.

| Option | Default | Meaning |
| --- | --- | --- |
| `direction` | vertical | Scroll direction |
| `isInfinite` | true | Rotate the pages in both directions, or stop at the last page and call `onReachedEnd`. A feed with fewer than 4 pages is repeated up to 4 views. |
| `prefetchThreshold` | 3 | Request the next page when this many pages remain |
| `scrollMode` | paging | `paging`: one page for each swipe. `momentum`: the feed flows, then snaps to the last page it reaches. |
| `impressionDwell` (Android: `impressionDwellMillis`) | 0 | A page counts as an impression after it stays visible this long |
| `warmPages` | 1 | Pages ahead that load and play muted in advance, so they start with no buffering. Capped by `prefetchThreshold`. 0 turns it off. Each warm page is one more running player. |
| `campaignKeys` | none | Use your own keys instead of the server list |
| `pageSize` / `statuses` / `order` | 10 / on-air + closed / descending | Server list query |
| `autoPlay` / `muteOnStart` | true / true | Playback on page change |
| `isScrollEnabled` | true | Allow user scrolling |
| `backgroundColor` | black | Feed background |
| `player` | default | `ShoplivePlayerConfiguration` for every page |
| iOS only: `bounces`, `showsScrollIndicator` | true / false | Scroll view behavior |

| Callback | When |
| --- | --- |
| `onPageChanged(index, page)` | The visible page changes |
| `onImpression(index, page)` | A page is shown and stayed visible for `impressionDwell`. Use it for impression logs |
| `onPlayerEvent(campaignKey, event)` | Any player event |
| `onPlayerRequest(campaignKey, request)` | The player asks the app to act (see below) |
| `onLoadError` | A campaign list request fails |
| `onReachedEnd` | The user reaches the last page and no more pages exist (`isInfinite` is false) |

Methods: `reload()`, `stopAll()`, `resume()`, and `isMuted`. To scroll, use `scrollTo(index:animated:)` on iOS and `scrollTo(index, smooth)` on Android.
Changing `options` applies direction, scrolling and background at once. Call `reload()` after
changing data options.

### Audio and video rules

- Only the visible page is unmuted. Warm pages are always muted, and they are muted before the visible page is set. Two pages never play sound at the same time.
- The visible page changes when a page fills more than half of the screen. Audio and video switch together, before the scroll ends.
- A warm page keeps its player. When it becomes visible, the feed only unmutes it. The video does not load again.
- The Shoplive SDK has no prepare or pause API. Warm start therefore means "play muted early". Set `warmPages` to 0 if the extra players cost too much.

### Impression and click logs

Bind closures to log what the user sees and taps. The kit sends no log by itself.

| View | Impression | Click |
| --- | --- | --- |
| Feed | `onImpression(index, page)` | The player draws the page, so taps go to the player. Use `onPlayerRequest` for actions such as a product tap. |
| Campaign list | `onImpression(item, index)`, set by `impressionVisibleRatio` and `impressionDwell` | `onSelect(item)` for the card, `onActionTapped(item)` for the button |
| Campaign card | Use the list, or call your own check | `onActionTapped(item)` |

```swift
feed.onImpression = { index, page in Analytics.log("feed_impression", page.campaignKey) }
list.onImpression = { item, index in Analytics.log("card_impression", item.campaignKey) }
list.onSelect = { item in Analytics.log("card_click", item.campaignKey) }
```

A list item is reported once for each `reload()`. A feed page is reported each time it is shown again.

## Campaign list, carousel and upcoming broadcasts

```swift
// Grid (default: 2 columns)
let list = ShopliveCampaignListView()
list.onSelect = { item in /* open item.campaignKey */ }
list.reload()

// Horizontal carousel
var carousel = ShopliveCampaignListView.Options()
carousel.layout = .carousel(itemWidth: 140)
carousel.card.posterAspectRatio = 3.0 / 4.0

// Scheduled broadcasts with an action button
let upcoming = ShopliveCampaignListView(options: .upcoming(actionTitle: "알림 받기"))
upcoming.onActionTapped = { item in /* set a reminder for item.campaignKey */ }
```

```kotlin
val list = ShopliveCampaignListView(context)
list.onSelect = { item -> /* open item.campaignKey */ }
list.reload()

val carousel = ShopliveCampaignListView.Options(layout = ShopliveCampaignListView.Layout.Carousel(140))
val upcoming = ShopliveCampaignListView(context, ShopliveCampaignListView.Options.upcoming("알림 받기"))
upcoming.onActionTapped = { item -> /* set a reminder for item.campaignKey */ }
```

| Option | Default | Meaning |
| --- | --- | --- |
| `layout` | grid, 2 columns | Grid (`columns: 1` is a list), carousel, or your own layout (`custom`) |
| `pageSize` / `statuses` / `order` | 20 / on-air + closed / descending | Server list query |
| `prefetchThreshold` | 4 | Request the next page when this many items remain |
| `isRefreshEnabled` | true | Pull to refresh (not in the carousel) |
| `card` | default style | Card style: aspect ratio, corner radius, visible parts, fonts, colors, texts |

The card texts (`LIVE`, `예정`, `종료`, `다시보기`) and the date format are part of the card style,
so you can localize them. Poster images use a small built-in loader with a memory cache.

### Custom layout

Use the platform layout APIs to build your own arrangement. The list view stays in charge of
paging, loading and the cards.

```swift
var options = ShopliveCampaignListView.Options()
options.layout = .custom {
    UICollectionViewCompositionalLayout { _, env in
        let item = NSCollectionLayoutItem(layoutSize: .init(
            widthDimension: .fractionalWidth(0.5), heightDimension: .estimated(260)))
        let group = NSCollectionLayoutGroup.horizontal(layoutSize: .init(
            widthDimension: .fractionalWidth(1), heightDimension: .estimated(260)), subitems: [item, item])
        return NSCollectionLayoutSection(group: group)
    }
}
let list = ShopliveCampaignListView(options: options)
list.cardConfigurator = { card, item, indexPath in /* change the card */ }
list.collectionView.contentInset.bottom = 24   // the UICollectionView is open
```

```kotlin
val options = ShopliveCampaignListView.Options(
    layout = ShopliveCampaignListView.Layout.Custom { context ->
        StaggeredGridLayoutManager(2, StaggeredGridLayoutManager.VERTICAL)
    },
)
val list = ShopliveCampaignListView(context, options)
list.cardConfigurator = { card, item, position -> /* change the card */ }
list.recyclerView.addItemDecoration(MyDecoration())   // the RecyclerView is open
```

In a custom layout the layout decides the card size. On iOS the card measures itself, or use
`ShopliveCampaignCardView.height(forWidth:style:)`. Pull to refresh is off for custom layouts.

## Preview player and floating player

```swift
let preview = ShopliveCampaignPreviewView()
preview.play(campaignKey: "{CAMPAIGN_KEY}")     // muted by default
preview.stop()

let floating = ShopliveFloatingPlayer()
floating.onClosed = { reason in print(reason) }
floating.present(campaignKey: "{CAMPAIGN_KEY}")
floating.close()
```

```kotlin
val preview = ShopliveCampaignPreviewView(context)
preview.play("{CAMPAIGN_KEY}")

val floating = ShopliveFloatingPlayer(context)
floating.present("{CAMPAIGN_KEY}")
floating.close()
```

The SDK draws the floating window. Position, size, drag-to-close and mute are options.

## Catalog app

`Examples/` holds a catalog app for each platform. Every component has a screen with an
**Options** panel: switches, sliders, steppers and segmented controls change the options live.
Use it to see what each option does, or to show the components to your team.

| Platform | Open | Run |
| --- | --- | --- |
| iOS | `Examples/iOS` | `brew install xcodegen`, then `xcodegen generate` and open `ShopliveUIKitSample.xcodeproj` |
| Android | `android` (module `sample`) | `./gradlew :sample:installDebug` |

The apps ship with no content. They load campaigns from your Shoplive account, so enter your
access key in **Settings** on first launch. The key stays on the device. You can also set the
`SHOPLIVE_ACCESS_KEY` environment variable.

## Handling player requests

The player asks the app to open links, apply coupons and run custom actions. The app decides what
to do, so set `onPlayerRequest`.

```swift
feed.onPlayerRequest = { key, request in
    switch request {
    case .navigation(let url):
        UIApplication.shared.open(url)
    case .coupon(let id, let respond):
        respond(.init(id: id, success: true))
    default:
        break
    }
}
```

```kotlin
feed.onPlayerRequest = { key, request ->
    when (request) {
        is ShoplivePlayerRequest.Navigation ->
            startActivity(Intent(Intent.ACTION_VIEW, Uri.parse(request.url)))
        else -> Unit
    }
}
```

## Use the source as a sample

Copy `Sources/ShopliveUIKit/ShopliveFeedView.swift` or
`android/shoplive-ui-kit/src/main/kotlin/cloud/shoplive/uikit/ShopliveFeedView.kt` into your app and
change it. Each file uses only the public API of the Shoplive SDK.

## Publishing (maintainers)

1. Bump the version in `Sources/ShopliveUIKit/ShopliveUIKit.swift` and `android/shoplive-ui-kit/build.gradle.kts`.
2. iOS: push the tag `1.0.0`. Swift Package Manager resolves the tag directly.
3. Android: run `gradle -p android :shoplive-ui-kit:publishReleasePublicationToRepoRepository`.
   Copy `android/build/maven-repo/` to the root of the `maven-repo` branch and push it.

## License

MIT. See [LICENSE](LICENSE).
