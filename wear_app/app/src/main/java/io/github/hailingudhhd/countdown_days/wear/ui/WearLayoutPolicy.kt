package io.github.hailingudhhd.countdown_days.wear.ui

enum class WearDisplayShape { ROUND, SQUARE }

data class WearLayoutMetrics(
    val shape: WearDisplayShape,
    val widthDp: Int,
    val heightDp: Int,
    val density: Float,
    val horizontalPaddingDp: Float,
    val topPaddingDp: Float,
    val bottomPaddingDp: Float,
    val titleSizeSp: Float,
    val bodySizeSp: Float,
    val cornerRadiusDp: Float,
    val compact: Boolean,
    val goldenSlug: String,
)

/**
 * Pure layout policy for small round and square wrist viewports. It consumes
 * logical size, density and shape only so it is unit-testable without an
 * emulator and never depends on a device brand or fixed resolution.
 */
object WearLayoutPolicy {
    fun compute(
        widthDp: Int,
        heightDp: Int,
        density: Float,
        isRound: Boolean,
    ): WearLayoutMetrics {
        val shortest = minOf(widthDp, heightDp)
        val compact = shortest < 200
        val shape = if (isRound) WearDisplayShape.ROUND else WearDisplayShape.SQUARE
        val horizontal = if (isRound) {
            (widthDp * 0.15f).coerceIn(14f, 30f)
        } else {
            (widthDp * 0.085f).coerceIn(10f, 20f)
        }
        val top = if (isRound) (heightDp * 0.14f).coerceIn(22f, 40f) else 16f
        val bottom = if (isRound) (heightDp * 0.16f).coerceIn(24f, 46f) else 18f
        return WearLayoutMetrics(
            shape = shape,
            widthDp = widthDp,
            heightDp = heightDp,
            density = density,
            horizontalPaddingDp = horizontal,
            topPaddingDp = top,
            bottomPaddingDp = bottom,
            titleSizeSp = if (compact) 15f else 18f,
            bodySizeSp = if (compact) 12f else 14f,
            cornerRadiusDp = if (isRound) 22f else 14f,
            compact = compact,
            goldenSlug = when {
                isRound && compact -> "watch_small_round"
                isRound -> "watch_round"
                compact -> "watch_small_square"
                else -> "watch_square"
            },
        )
    }
}
