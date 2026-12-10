package org.redgreenbox.vkpatch

import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Shape
import androidx.compose.ui.graphics.luminance
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp

// One palette for the main screen, nested cards, dialogs, logo and actions.
// Colors are opaque; foreground contrast is independent of underlying content.
@Composable
private fun studioDark() = MaterialTheme.colorScheme.surface.luminance() < 0.3f

@Composable
internal fun studioPageBrush(): Brush = Brush.linearGradient(
    if (studioDark()) listOf(Color(0xFF19376C), Color(0xFF101A35), Color(0xFF322065))
    else listOf(Color(0xFFE0EBFF), Color(0xFFF2F5FE), Color(0xFFE7DFFF))
)

@Composable
internal fun studioCardBrush(raised: Boolean = false, selected: Boolean = false): Brush {
    val colors = when {
        studioDark() && selected -> listOf(Color(0xFF2B4073), Color(0xFF3B306C))
        studioDark() && raised -> listOf(Color(0xFF283B60), Color(0xFF352C56))
        studioDark() -> listOf(Color(0xFF203457), Color(0xFF192544), Color(0xFF2B214A))
        selected -> listOf(Color(0xFFDCE7FF), Color(0xFFE8DFFF))
        raised -> listOf(Color(0xFFE6ECF9), Color(0xFFEDE6F8))
        else -> listOf(Color(0xFFF8FBFF), Color(0xFFFBFCFF), Color(0xFFF0EAFB))
    }
    return Brush.linearGradient(colors)
}

@Composable
internal fun studioActionBrush(enabled: Boolean): Brush = Brush.horizontalGradient(
    when {
        enabled -> listOf(Color(0xFF215BCB), Color(0xFF6433CA))
        studioDark() -> listOf(Color(0xFF263B63), Color(0xFF45305F))
        else -> listOf(Color(0xFFDCE7FF), Color(0xFFE9DFFD))
    }
)

@Composable
internal fun Modifier.studioPanel(shape: Shape, raised: Boolean = false): Modifier =
    clip(shape).background(studioCardBrush(raised = raised))
        .border(1.dp, MaterialTheme.colorScheme.outlineVariant, shape)

@Composable
internal fun StudioSurface(
    modifier: Modifier = Modifier,
    shape: Shape = RoundedCornerShape(22.dp),
    content: @Composable () -> Unit
) {
    Surface(modifier = modifier.studioPanel(shape), shape = shape,
        color = Color.Transparent, contentColor = MaterialTheme.colorScheme.onSurface,
        content = content)
}

@Composable
internal fun StudioBrandIcon(size: Dp) {
    Box(Modifier.size(size).clip(RoundedCornerShape(24))
        .background(studioActionBrush(true)), contentAlignment = Alignment.Center) {
        Image(painterResource(R.drawable.studio_brand_mark), contentDescription = null,
            modifier = Modifier.size(size * 0.78f))
    }
}
