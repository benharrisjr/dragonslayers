// A colour picked as it looks on screen (sRGB) -- a vertex colour, a tint handed over per
// instance, a colour a shader paints for itself -- as the renderer wants it, in linear light.
// Uniforms and textures hinted `source_color` are converted by the renderer and never need this.
// (The Compatibility renderer, which phones, the browser and old machines use, takes a
// fragment's colours as they look already, so there this hands them back untouched.)
#ifndef PAINTED
#define PAINTED

vec3 painted(vec3 colour) {
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	return colour;
#else
	colour = max(colour, vec3(0.0));
	return mix(pow((colour + 0.055) / 1.055, vec3(2.4)), colour / 12.92,
			lessThan(colour, vec3(0.04045)));
#endif
}

#endif
