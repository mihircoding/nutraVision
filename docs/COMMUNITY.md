# Running the community

Patients aged 18 or over can talk to each other in More › Community. This page is for you, the owner.

## Turn it on

Run `supabase/migrations/0012_community.sql` in the Supabase SQL editor before you install an app version that has the community. It's safe to run twice. Until then the app says the community isn't available yet.

## Every day, about 5 minutes

The app promises that reports are looked at **within 24 hours**, and Apple checks for this. Nothing emails you about a report, so put it in your calendar.

1. Open the Supabase SQL editor.
2. Copy query 1 from [`supabase/moderation.sql`](../supabase/moderation.sql) and run it. It lists the open reports, with `self_harm` first. `overdue` is true after 24 hours.
3. Read `reported_text` and decide:

| What you see | What to do |
| --- | --- |
| Fine, just a disagreement | Query 3: shows it again and closes the reports |
| Breaks the guidelines | Query 2: hides it |
| Hate, threats, selling, or someone who keeps doing it | Query 4: bans the author. Everything they wrote disappears. After a ban for some days, only what was reported stays hidden |
| Someone may be in danger | See below |
| Already deleted by its author | Query 5 closes the report. Query 4 still works |

4. Check nutravision7@gmail.com: people who were banned or who have a problem write there.

If you go away, ask someone you trust to do this for you.

**If someone may be in danger:** you aren't an emergency service, and neither is the app. The app already shows 988 before such a post is sent, but it doesn't tell you and stores nothing about it. Don't hide a post only because someone asks for help. If it names a plan, a place or a time, call 988 or 911 and ask what to do.

## What happens by itself

- Links, email addresses, phone numbers, slurs, selling and eating-disorder promotion are refused before they're posted. Change the word list with query 9.
- When three different people report the same post or reply, it's hidden until you decide. One person can't do that alone.
- Each account can write 5 posts an hour and 10 a day, and 30 replies an hour and 100 a day.
- People who block each other don't see each other, even if one leaves and joins again.
- Leaving the community, or deleting the account, deletes the person's posts.

## What it can't do

- Someone who is banned can make a new account with another email address.
- Age comes from the birth date people type. Nobody checks it.
- Three fake accounts could hide a post until you look at it.
- The word list catches common insults only. Reports catch the rest.

## Privacy

Members see a display name, never a name, email, condition or diary. The moderation queries don't show real names either. You could look them up in the database: don't, unless someone is in danger or the law requires it.

A report keeps a copy of the text, even if the author deletes the post. Once a month, run query 10 to delete closed reports older than 6 months, as the privacy policy says.

## App Store answers that change

- **Age rating › User-Generated Content: Yes.** Until now it was No. Leave Messaging and Chat on Yes. Let Apple work out the rating from your answers. You can choose a higher one yourself; 18+ matches the community's own limit. Read Apple's description of Social Media there too, and answer Yes if it fits the community.
- **App privacy:** nothing new to tick. User Content › Other User Content is already on the list and now also covers posts, replies, display names and reports. Keep it "linked to the user": posts are linked to an account in our database even though other members can't see whose it is.
- **Review notes:** Apple's rule 1.2 asks five things of apps where people post. Write this:

> The community is in More › Community and needs a patient account whose birth date is 18 or over. Members agree to guidelines that don't tolerate objectionable content or abusive users before they can read or post. Posts are filtered on the server. Every post and reply has a "..." menu to report it or block its author; three reports hide it automatically. We review reports within 24 hours, remove the content and ban the author. Contact: nutravision7@gmail.com, shown in the app under Community settings.

Before you submit, join with the reviewer's demo account and write two or three friendly posts from another account, so the reviewer finds something to report and block.
