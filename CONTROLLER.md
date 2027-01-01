# Steam Controller setup

A **grip** here is a clickable button on the back of the controller. Treat it like Shift for your thumbs. Hold the right rear button and A marks Skull. Release it and A goes back to your usual action. Steam switches the controls and sends ordinary keys to WoW. For each grip action, Mansaber Tools sees the keyboard shortcut. [Valve’s guide to layers](https://partner.steamgames.com/doc/features/steam_controller/action_set_layers?language=english) explains how unchanged controls carry over.

## Bind the keys

1. Finish any other binding edits, then open `/mansaber controller` outside combat. Check the **Account** or **Character** scope. Opening the card changes nothing.
2. Review the gold suggestions. A **star (\*)** means the original key is busy and the addon found a free alternative. It tries spare function keys and number pad keys, then modified combinations. Already assigned actions keep their keys, including secondary and gamepad bindings.
3. Click **Apply free keys**. This saves the active WoW binding set. The addon rechecks ordinary bindings and temporary overrides before each change. If a proposed key becomes busy, review the updated suggestions before clicking again. Red or **(?)** entries couldn't be safely assigned. Set those manually under **Key Bindings → AddOns → Mansaber Tools**.
4. Take a photo of the green keys to use in Steam. Check Steam and desktop shortcuts separately. WoW can't see them.

## Set up the right grip in Steam

Start with just one button. Use the controller layout for the Steam shortcut that launches the game, such as **World of Warcraft Forever**. Launch through that same entry when testing. [Valve’s configurator overview](https://store.steampowered.com/news/group/45479024/view/508485755865138098) covers per-game layouts.

1. Connect the controller. In the Steam Library select **Warcraft Forever → controller icon → Controller Layout**. Enable Steam Input for the shortcut if prompted. Save a copy with **Export Layout**. If you see **Enable Back Grip Buttons**, turn it on.
2. Choose **Edit Layout → Action Sets**. Open the gear beside **Default** (or your usual gameplay set), choose **Add Layer**, and name it **Tank**.
3. Select **Default** again. Under **Buttons → Extended Buttons**, choose a spare right rear button, for example **R5**. Set its command to **Action Sets → Hold Action Set Layer → Tank**. Keep **Regular Press**. The word **Hold** matters. It removes the layer on release.
4. Switch the editor from **Default** to **Tank**. Under **Buttons → Face Buttons**, replace A's inherited command with **Keyboard → the green key for Mark Skull**. For example, select F6 if the card shows F6. Leave the rear button inherited. Leave movement and targeting unchanged.
5. Return to WoW. Target an unmarked mob, hold R5, tap and release A, then release R5. Expect one Skull. Check A alone in a safe spot. It should still perform its original action.
6. Add the remaining Tank controls below. For left pad directions, select **Directional Pad** with **4 Way (No Overlap)** in that layer. Disable turbo, repeat and toggle. For a key such as Shift-F7, assign Shift first, then use the gear beside it → **Add sub command** → F7. For NUMPAD1 choose **Numpad → 1** and check Num Lock.

## Bare B and native gamepad windows

**LFG, Bags, and Fishing do not require a Steam Input layer.** Once open (or with a fishing rod equipped), they respond directly to native gamepad buttons and yield cleanly to combat and other UI windows.

**Bare B closes the whole toolkit.** Keep the base B button sending gamepad B. In the Tank grip layer replace its inherited B command with the indicated keyboard shortcut so it sends only one input (`Right grip + B` marks Square). Outside a grip layer, a plain B press cancels unsaved edits in Mansaber edit boxes and closes visible Mansaber windows (or steps back cleanly in LFG and Bags). In combat, protected windows close once combat ends. An existing native B action, temporary override, modifier, or outside text field takes priority. No keyboard B, Escape, or controller binding is installed for this behavior.

## Suggested Quick Marks layout

Use the **green keys** from `/mansaber controller` wherever they differ from these examples.

| Control | Right grip · Tank |
| --- | --- |
| A | F6 · Skull |
| X | F7 · Cross |
| Y | F8 · Moon |
| B | F9 · Square |
| Left pad up | F10 · Next mark |
| Left pad down | F11 · Clear mark |
| Left pad left | Ctrl-F10 · Reset marks |
| Left pad right | Keep normal targeting |
| Right pad | Mouse for mouseover marks |

Optional keys **Ctrl-F6 through Ctrl-F9** cover Star, Circle, Diamond, and Triangle in order, and **Shift-F5** toggles the LFG window. For direct gamepad input, try a spare button in the same Forever binding menu. If it registers, check the displayed key and test a single press and release. Use only one input path per button so it can't send both gamepad and keyboard actions. If the client doesn't accept it, keep keyboard emulation.

If a layer sticks, check that the base grip uses **Hold Action Set Layer** and that the layer inherits that grip. If a button performs two actions, remove its extra command and replace the inherited button mapping in the layer. Restore your exported layout if necessary. Turning marks off leaves the WoW keys assigned. Unbind unwanted shortcuts in Forever.

## Mark a pull

Version 1.2.3 sends the assigned mark shortcuts to WoW's secure raid target button. It uses temporary, non-priority click bindings only where the saved and active commands both match the same Mansaber mark. No Steam edits or saved key changes are needed. Disabling marks removes those temporary bindings. Change mark settings outside combat. The Reset binding also works in combat.

If WoW blocks a mark, dismiss the popup and run `/mansaber diag` before reloading. Record the last blocked action and the Skull line. For example, a working F6 assignment should show `F6 / CLICK MansaberToolsMarkButton:SKULL`. If a new raid role is granted in combat, the secure button may need combat to end before it recognizes the new permission.

Select an enemy with your normal targeting control. Press **Next mark** once per mob. The default order is **Skull → Cross → Moon → Square**, then Skull again. Reset starts a new pack without clearing any icons. A direct icon or Clear leaves the sequence position unchanged.

- **Target only** ignores the pointer. **Mouseover first** uses the unit under the pointer, including friendly units, and falls back to your target when there is no mouseover. Clear uses the same rule.
- Change the mode or edit the order in **Settings → Marks** (or click **Marks Settings** on the setup card, or use `/mansaber marks`). Each icon can appear at most once. Settings are account-wide and the next position resets on reload.
- A missing unit, unreadable permission, raid without leader or assistant permission, or reported failure leaves the order in place. The addon makes one request per press. If the client silently ignores a request, the order can still advance. Use Reset to resynchronize.

## Navigate LFG natively (no Steam overlay required)

With **MansaberTools_LFG** open and out of combat, the LFG window responds directly to your controller's D-Pad, shoulders, and face buttons — matching the native gamepad feel of **MansaberTools_Bags** without needing any Steam Input Action Set Layer or extra keyboard shortcuts:

- **D-Pad Up / Down:** Move row selection up and down (auto-scrolls Applicants and steps across pages on Contacts).
- **D-Pad Left / Right:** Cycle role filters (`All` / `Tank` / `Heal` / `DPS` / `Need`) on Applicants, or flip pages / role filter on Contacts.
- **LB / RB (`PADLSHOULDER` / `PADRSHOULDER`):** Switch between the **Applicants** and **Contacts** tabs.
- **A (`PAD1`):** Toggle the full Details tooltip (whispers, zone/distance, language, note, and live listing evidence), or confirm the highlighted item when the Action Menu is open.
- **X (`PAD3`):** Run a secure `/who` lookup — automatically targets the selected player when eligible, otherwise runs **Who Next** on the queue. (Consumes X when unarmed so toolbar abilities cannot fire while LFG is open.)
- **Y (`PAD4`):** Open the gamepad-navigable Action Menu for the selected applicant or contact (`Invite`, `Whisper`, `Pin / View Contact`, `Set Note`, `Ignore`, `Dismiss` / `Queue Filtered`, `Toggle Preferred`, `Delete`). Navigate with **D-Pad Up / Down**, confirm with **A**, close with **B** or **Y**.
- **B (`PAD2`):** Layered Back — closes the Action Menu → dismisses Details → clears selection → closes the LFG window.
- **Safe coexistence & toggle:** Native gamepad shortcuts pause overlapping action-bar bindings only while LFG is open outside combat, and can be toggled anytime in **Settings → LFG → Gamepad D-Pad & face button navigation**. Entering combat clears selection, closes the Action Menu, and suspends navigation.

## Browse bags

With **MansaberTools_Bags** open and out of combat, the bag window works like the vanilla WoW gamepad bag — with 2D grid navigation, automatic tooltips, auto-scrolling, and taint-free item actions routed directly to WoW's native bag slot buttons:

- **Move focus:** Use gamepad **D-Pad** (`PADDUP` / `PADDDOWN` / `PADDLEFT` / `PADDRIGHT`) for full 2D grid movement across rows, columns, and sections (retaining your column across shorter rows), or **L5 + Up / Down** (`Previous row` / `Next row`) to step slot by slot. While Bags is open out of combat, handled gamepad D-Pad presses are consumed so toolbar bindings on those buttons do not fire. A gold focus ring highlights the active slot, shows its item tooltip on the left automatically, and scrolls the window to keep it in view.
- **Grab / Pick Up / Place / Swap:** With any slot focused (including the **Free Space** tile), press gamepad **A** (`PAD1`) or **L5 + A** (`Details`) to route a taint-free `LeftButton` click onto that slot.
- **Use / Equip / Sell / Bank & Guild Bank Move (`X`):** With a non-empty bag item focused, press gamepad **X** (`PAD3`) or **L5 + X** (`Who Selected`) to route a taint-free `RightButton` click onto that Blizzard item button (Use, Equip, Sell at vendor, Deposit to Bank or Guild Bank, Attach to mail, or Add to trade). When **Bank** or **Guild Bank** is open and has focus, pointing at a Bank or Guild Bank item and pressing **X** moves it back into your bags (routing a `RightButton` click on named Blizzard bank/guild-bank buttons, with `AutoStoreGuildBankItem` / `PickupContainerItem` fallback for unnamed slots). When a focused bag item is consumed, sold, or deposited, focus stays in place on the next slot.
- **Item Context Menu:** Press gamepad **Y** (`PAD4`) or **L5 + Y** (`Cycle role filter`) to open the item context menu next to the focused slot:
  - **Use / Equip / Sell / Deposit** and **Grab / Pick Up** (taint-free routed clicks on **A**),
  - **Bind to Action Bar** (choose the first empty slot or any slot 1–12),
  - **Split Stack** (half stack onto cursor for stacked items),
  - **Link in Chat**, **Clear Recent**, **Next Section**, **Sort Bags**,
  - **Destroy Item** (two-step confirmation defaulting to **Cancel** before deleting).
  - Navigate the menu with **D-Pad Up / Down**, confirm with **A**, and step back / close with **B** or **Y**.
- **Switch windows (`LT` / `RT`):** When a vendor, bank, mail, trade, auction, or character window is open alongside Bags, the interaction window keeps initial focus so D-Pad and **A** work natively there. Press **Right Trigger (`PADRTRIGGER`)** or **Left Trigger (`PADLTRIGGER`)** to move focus into Bags (highlighting the bag border in cyan and focusing a slot), and press **LT** or **RT** again to hand focus right back to the vendor/inventory window.
- **Close / Ungrab (`B`):** If the context menu is open, **B** (`PAD2`) or **L5 + B** (`Back`) steps back / closes the menu. If you are holding an item on the cursor, **B** or **L5 + B** ungrabs it (`ClearCursor()`) without closing your bags. Otherwise **L5 + B** clears an active search, clears focus, then closes the window; bare **B** closes all visible Mansaber windows.
- **Safe coexistence & toggle:** Native gamepad D-Pad / `A` / `X` / `Y` shortcuts pause ordinary action-bar bindings on those buttons only while Bags is open out of combat, and still defer to another addon's active overrides and `GamePadCursorLeftClick` / `GamePadCursorRightClick` / `GamePadEmulate*` CVars. Closing Bags restores your normal toolbar bindings immediately. You can turn native gamepad face/D-Pad handling off anytime under **Settings → Bags → Behavior → Gamepad D-Pad & face button navigation** while keeping the left-grip controls active. Entering combat clears focus and suspends navigation.

## Fish with a single button

With **MansaberTools_Fishing** enabled, bind **Fishing button** under **Key Bindings → AddOns → Mansaber Tools** (for example, to gamepad **X** / `PAD3` or any key). Whenever a fishing rod is equipped out of combat, that binding becomes a one-button fishing control:

- **Cast (while idle):** Routes the bound key to a secure Fishing button (`MansaberToolsFishButton`) so pressing it casts Fishing on key-down.
- **Reel in (while channeling):** While Fishing is channeling, the bound key automatically switches to WoW's native `INTERACTTARGET` binding so pressing it reels in the bobber via Soft Target Interact (releasing the button will not recast). Once the cast ends, it immediately returns to casting Fishing.
- **Automatic UI & combat safety:** When no fishing rod is equipped, or while Bags, LFG, Ignore, Settings, the Controller card, or a Blizzard interaction window (Vendor, Bank, Guild Bank, Mail, Trade, Auction, Gossip, Quest, Loot) is open, the override yields cleanly. Entering combat immediately clears the fishing override via a secure `[combat]` state driver so combat actions remain unobstructed.
- **Toggle or check status:** Enable or disable Fishing in **Settings → Core → Suite & Addons** or via `/mansaber fish [on/off, status]`. Make sure WoW's **Interact Key (`SoftTargetInteract`)** is enabled in game options so `INTERACTTARGET` grabs the bobber.

## Cast Bar unlock & positioning

**MansaberTools_CastBar** is click-through during normal gameplay and inherits Blizzard's **Edit Mode** castbar position and size automatically by default (never interfering with combat or other modules). When you want to preview or fine-tune a custom position with a controller, run `/mansaber castbar unlock` or click **Toggle Preview** under **Settings → Cast Bar**:

- **D-Pad (`PADDUP` / `PADDDOWN` / `PADDLEFT` / `PADDRIGHT`):** Nudge the castbar position (automatically switching to Custom position mode).
- **LB / RB (`PADLSHOULDER` / `PADRSHOULDER`):** Toggle between fine (`1px`) and coarse (`10px`) nudge steps.
- **A (`PAD1`):** Cycle the live preview sample between **Normal Cast**, **Channel**, and **Craft Queue (50x)**.
- **X (`PAD3`):** Reset the castbar back to following Blizzard's **Edit Mode** position and scale (`208×22`).
- **B (`PAD2`):** Lock and close the preview cleanly. Entering combat also exits preview automatically.

## Swing Timer unlock & positioning

**MansaberTools_SwingTimer** starts paused by default (enable it in **Suite & Addons** or `/mansaber swing on`). It is click-through during combat and defaults to the **center of the screen** so it is immediately visible to place where you want (with optional **Below Cast Bar** / **Above Cast Bar** anchor modes in Settings). When you want to preview or move it with a controller, run `/mansaber swing unlock` or click **Toggle Preview** under **Settings → Swing Timer**:

- **D-Pad (`PADDUP` / `PADDDOWN` / `PADDLEFT` / `PADDRIGHT`):** Nudge the swing bar position (automatically switching to Custom position mode).
- **LB / RB (`PADLSHOULDER` / `PADRSHOULDER`):** Toggle between fine (`1px`) and coarse (`10px`) nudge steps.
- **A (`PAD1`):** Cycle the live preview sample between **2H + Heroic Strike**, **Dual Wield (MH + OH)**, **Hunter Auto Shot (Clip Zone)**, and **Melee Out of Range**.
- **X (`PAD3`):** Reset the swing timer back to the center of the screen (`208×14`).
- **B (`PAD2`):** Lock and close the preview cleanly. Entering combat also exits preview automatically.

## Forever verification

Use the [M1 verification and test plan](verification/M1.md) for a controller-only pull, two simulated applicants, live Who and group permissions. Record results there.
