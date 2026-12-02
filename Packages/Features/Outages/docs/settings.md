# Settings

In DataFolder/outages.json, chosen in the tab or in Settings › Features. A key that can't be read is not chosen, or off.

| Setting | Default | Notes |
| --- | --- | --- |
| `region` | none | A region's id, such as `poltava`. One that leaves the list is asked for again |
| `operator` | the region's first | Only Dnipropetrovsk Oblast has two: `dtek-dnipro` and `cek` |
| `queue` | none | As the operator writes it: `5.1`, or `7` for a Chernivtsi group |
| `showsInNotch` | off | While off by the schedule, until when in the notch; a flash 10 minutes before an outage |
| `notifies` | off | A notification 10 minutes before an outage; turning it on asks for the permission |
