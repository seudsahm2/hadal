# Consent, age and store rules

Reviewed on 25 December 2026 for P10.1, from the pages listed at the end. This is a developer's reading, not legal advice. Read the pages again before the first store upload, because the rules change.

## Decisions

| Question | Decision | Why |
| --- | --- | --- |
| Who is the game for? | 13 and older. Choose 13–15, 16–17 and 18+ in Play Console, nothing below. | Combat, online play and public names. Under 13 would bring the Families policy: an age question and only approved ad networks. |
| Does the game ask for an age? | No. The online rules say 13 or older. | A birthday is one more private thing to protect. The rules ask for an age question only when children are part of the audience. |
| Which ads? | Everybody gets ads for teenagers (`AgeRestrictedTreatment.teen`), at most rated PG. | The age is unknown. These ads are not personal. They may pay less. Changing this needs a known age and a new decision. |
| When does the ad system start? | Only after Google's consent tool says `canRequestAds`. | Before that no ad may be asked for. |
| What if the player says no, or nothing answers? | No ad, no button for one, and the game is complete. | Base rewards never depend on an ad. |

## What the store asks for, and where the game stands

| Rule | State |
| --- | --- |
| Consent before ads, asked at every start | Done. Asked on the home screen, never over a race. |
| A way to change the answer later | Done. Account, Privacy and rules, Ads. The button shows where Google requires it. |
| Full-screen ads only at a natural break, never by surprise | Done for offline races: only after the results, loaded beforehand. More limits come with P10.5. |
| Rewards named before the ad, and the word "ad" on the button | Done for both rewards in the game. |
| Rules accepted before a player creates something others see | Done. Asked once before the first online action, and again when the rules change. |
| Report and block in the app, and somebody who acts on it | Done with P08.3. The developer reads the reports. |
| Delete the account in the app | Done. Finished races stay without a name. |
| Delete the account from a web page, without the app | **Open.** Needs a page. |
| Privacy policy on a public page and in the app | The app shows a summary. The [draft](PRIVACY_POLICY.md) **needs a contact address and a page.** |
| Data safety form | Answers below. **To be entered in Play Console.** |
| Real ad identifiers and a consent message in AdMob | **Open.** The app has Google's public test identifiers. |
| Age signals from Google Play | Not used. The rules differ by country and change in 2027. Sources disagree on what is required. **To be read again before release.** |
| Apple: app identifier for ads, tracking question, own privacy form | **Open.** There is no iOS release yet. The iOS app has no ad identifier and must not be shipped like this. |

## Answers for the Data safety form

Everything travels encrypted. Players can ask for deletion.

| Data | Why | Shared |
| --- | --- | --- |
| E-mail address, only with Google sign-in | Account | No |
| User identifier | Account, online races | No |
| Pilot name, friends, blocks, rivals, reports | Online play | Name and results are public to other pilots |
| Races, rank, progress | Online play, keeping progress | Races and rank are public to other pilots |
| Crash reports, installation number | Fixing the game | Google Firebase processes them |
| Device identifiers, approximate place from the internet address, use of ads | Advertising | Google AdMob |
| Purchases | From the first real purchase on | RevenueCat processes them |

Quick messages are fixed sentences. The host passes them on and saves none.

## What only the developer can do

1. Choose a contact address that players may see, and a web address. Put the privacy policy and a page for account deletion there.
2. Open an AdMob account, add the app, create the consent messages for Europe and for the US states, and give the app identifiers.
3. Enter target age, ads, data safety and content rating in Play Console.
4. Decide whether the icon, pictures and text of the store page could look like a game for children. Google may refuse a 13+ game for that.

## To be tried on a phone

Tried on the A56 in Ethiopia: Google answered that no question is needed, and the ads started 0.3 seconds after that answer. The question itself has not been seen on a phone. Still to try: once as a player in Europe (`DebugGeography.debugGeographyEea`), accepted, declined and changed later, once in a US state, and once without internet.

## Sources

- [Consent for Flutter](https://developers.google.com/admob/flutter/privacy)
- [Age treatment and rating of ads](https://support.google.com/admob/answer/6219315), [in Flutter](https://developers.google.com/admob/flutter/targeting)
- [Content made by players](https://support.google.com/googleplay/android-developer/answer/9876937)
- [Account deletion](https://support.google.com/googleplay/android-developer/answer/13327111)
- [Target audience](https://support.google.com/googleplay/android-developer/answer/9867159), [Families](https://support.google.com/googleplay/android-developer/answer/9893335)
- [Full-screen ads](https://support.google.com/admob/answer/6066980)
- [Age signals](https://support.google.com/googleplay/android-developer/answer/16706838)
