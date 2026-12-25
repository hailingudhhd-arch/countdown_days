#ifndef RUNNER_RENDERER_SELECTION_H_
#define RUNNER_RENDERER_SELECTION_H_

struct CountdownRendererSelection {
  bool use_impeller;
  bool legacy_intel_compatibility;
};

CountdownRendererSelection SelectCountdownRenderer(bool requested_impeller,
                                                  bool force_skia,
                                                  bool force_impeller);

// Report the selected backend, independently of the saved preference.
CountdownRendererSelection GetCountdownRendererSelection();

#endif
