# Flume/Cogent Transit Packet Loss (2026-09-02)

## Symptom

Only *some* destinations, but across multiple people, machines, and browsers at
once: pages that partially load and then stop, and phones on which AdGuard
Private DNS (`dns.adguard.com`, DoT) will not connect though plain DNS works.
The fault is upstream of the house entirely: **do not reset the router or
modem.**

## Diagnosis

1. `ping` the gateway and a known-good CDN target first: if those are clean, the
   local network and WiFi are exonerated and there is no point resetting anything.
2. Sweep a spread of real sites with `curl -w` capturing
   `time_connect`/`time_appconnect`/`time_starttransfer`/`size_download`. The
   failure signature for "partially loads then stops" is a **200 response with
   0 bytes of body**, or a TLS handshake that completes and then stalls.
   Multi-second `time_connect` values (1s/3s/7s) are SYN retransmits.
3. `mtr -r -n` a failing destination *and* a working one, then compare. Here they
   diverged at hop 4 on entering Cogent's `154.54.x.x` backbone, with 60 – 90%
   loss persisting to the final hop.

The comparison that localized it, identical for three hops and diverging at
hop 4:

    WORKING (1.1.1.1)                     FAILING (heroscapers, <heroscapers-ip>)
    3. <isp-hop-3>     0%    4.9ms        3. <isp-hop-3>      0%     4.5ms
    4. <isp-hop-4a>    0%    4.3ms   <->  4. <isp-hop-4b>     0%     6.0ms
    9. 1.1.1.1         0%    5.5ms        5. <cogent-hop-a>  93%   <- Cogent
                                          22. <heroscapers-ip> 77%   166ms

**Latency is the tell, not loss alone:** ~6 ms at the last good hop, then
135 – 170 ms on entering Cogent, far beyond what geography explains (Hacker
News is hosted in San Diego and measured 145 ms). Destinations confirmed
failing: heroscapers `<heroscapers-ip>` 90%, access.paylocity `<paylocity-ip>` 60%,
news.ycombinator `<hn-ip>` 90%, AdGuard DNS `94.140.14.14` 80%.

**Intermediate-hop loss in `mtr` is usually an artifact**, not a finding:
routers deprioritize ICMP TTL-exceeded replies, so a middle hop can show heavy
loss while the path is perfectly healthy. Believe it only when the loss
persists to the final hop and direct `ping` to the destination IP corroborates
it.

## Why it hit so much traffic

Flume rides on Cogent: the house's public IP is itself Cogent address space and
the first external hop is Cogent, so there is no intermediate carrier. Even so,
not all Cogent-transited traffic was affected (AWS `us-east-1` was clean), and
Cogent's status page will not confirm a partial/regional degradation.

## Workaround, if it recurs

A Tailscale exit node tunnels past the broken path, but note:

- It is **per-device, not per-house**. You cannot run Tailscale on an Eero, and
  re-pointing the LAN default gateway through a tunnel box is invasive. Everyone
  who needs it installs Tailscale on their own machine and selects the exit node.
- Check the exit node's own path first, and verify the tunnel actually works
  before relying on it.
- EC2 egress is ~$0.09/GB, so this is for getting to specific broken sites, not
  for making the household route video through it.

## Do not misattribute a total outage to this

This Cogent fault is **route-specific**: some destinations fail while others stay
clean. A dead exit node or a dead uplink is **total**: nothing external answers
at all. So if *every* destination fails, including 1.1.1.1 and 8.8.8.8, stop
thinking about transit routing, check `sudo tailscale debug prefs | grep -i
exitnode` first, and see the exit-node trap section in this project's
`README.md` for the mechanism and the one-line recovery.

## Resolution

Cleared on its own about two and a half hours after being measured, with no
intervention and no report to Flume. Traffic still transits Cogent, but through
different hops: hop 5 became `<cogent-hop-b>` at 4.9 ms where it had been
`<cogent-hop-a>` at 93% loss, and latency now climbs gradually across the
continent (5 → 19 → 37 → 53 → 68 ms) instead of jumping straight to 134 ms.
One degraded segment inside Cogent, routed around. Nothing in the house was
ever involved.
