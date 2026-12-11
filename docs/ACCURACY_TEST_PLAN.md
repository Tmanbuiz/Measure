# WianTribe Measure — real-device accuracy validation

This is a required pre-release **manual** QA plan. A passing simulator build cannot validate a real camera, LiDAR, surface tracking or RoomPlan.

## Test hardware
- At least one supported iPhone with LiDAR and one without LiDAR; run a clean install and an upgrade.
- Bright daytime room, dim room, plain wall, textured wall, glass/reflection, patterned upholstery.
- A calibrated tape measure or known reference object; a second person independently checks values.

## Repeatable procedure
1. Mark reference distances at 20 cm, 50 cm, 1 m, 2 m, and 3 m.
2. Measure each reference 10 times with snap off, then 10 with snap on. Repeat on LiDAR and non-LiDAR devices.
3. Record reading, physical reference, absolute error, device, mode, lighting, distance, snap status and tracking quality.
4. Test vertical heights, angled lines and 1 m² / 4 m² flat shapes.
5. Scan rectangular and irregular rooms; compare individual walls and floor area to reference measurements.
6. Place a Fit box over marked floor tape; compare AR placement, orientation and dimensions; check for drift when walking.
7. Reopen saved photos, compare dimensions to values in Library, and verify exported PDFs and 3D models.
8. Deny camera access, interrupt with a phone call, background the app, rotate and resume; confirm graceful recovery.
9. With screen readers and large text, complete one measurement, one window plan and one room plan.

## Acceptance gate
- Record per-device median and 95th-percentile absolute error; define and approve practical thresholds only after benchmark data exists.
- No claims of millimetre precision, professional measurement accuracy, collision checking or guaranteed purchases.
- Any instability or safety-sensitive discrepancy in critical measurements blocks release.
- Test local storage recovery: corrupt a disposable JSON copy, verify warnings and protected original; verify good backups load.
- Confirm made-to-measure purchasing guidance always recommends checking critical dimensions with a physical tape.
