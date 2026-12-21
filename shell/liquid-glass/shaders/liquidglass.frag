#version 440
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    vec4 body;       // width, height, radius, shadow padding
#ifndef NATIVE_GLASS
    vec4 bubble;     // circle radius, gap, smooth union width, total width
    vec4 region;     // origin in backdrop, backdrop size
    vec4 optics;     // lens depth, dispersion, blur mix, shading
#endif
    vec4 shine;      // pointer position, pointer energy, specular gain
    vec4 profile;    // optical scale, notch flare or -1, textured / fg lightness, rim width
    vec4 finish;     // rim strength, sweep position, sweep opacity, tint density
    vec4 tint;       // Qt passes premultiplied colors
    vec4 rim;
    vec4 glow;
#ifndef NATIVE_GLASS
    vec4 backing;
#else
    vec2 material;   // reading surface, compositor refraction
    vec4 joins;      // left/right spring progress, adjacent corner radii
#endif
};
#ifndef NATIVE_GLASS
layout(binding = 1) uniform sampler2D backdrop;
layout(binding = 2) uniform sampler2D blurred;
#endif

float sat(float f) { return clamp(f,0.0,1.0); }
float sq(float f) { return f*f; }
float luma(vec3 c) { return dot(c,vec3(0.2126,0.7152,0.0722)); }
vec2 unit(vec2 v) { return v * inversesqrt(max(dot(v,v),0.00001)); }

// Return signed distance and analytic outward gradient. The top of the notch
// runs into the screen edge, so it has no horizontal rim.
vec3 field(vec2 p) {
    vec2 h = body.xy * 0.5;
    vec2 v = p - h;
    if (profile.y >= 0.0) {
        float f = min(profile.y,min(0.5*h.x,h.y));
        if (p.y < f) {
            vec2 arc = vec2(abs(v.x)-h.x,p.y-f);
            return vec3(f-length(arc), -unit(arc)*vec2(sign(v.x),1.0));
        }
        float r = clamp(body.z,0.0,min(h.x-f,h.y));
        vec2 q = vec2(abs(v.x)-h.x+f,v.y-h.y)+r;
        vec2 side = q.x > q.y ? vec2(1.,0.) : vec2(0.,1.);
        vec2 n = max(q.x,q.y)>0.0 ? unit(max(q,0.0)) : side;
        return vec3(length(max(q,0.0))+min(max(q.x,q.y),0.0)-r,n*vec2(sign(v.x),1.));
    }
    float r = clamp(body.z, 0.0, min(h.x,h.y));
    vec2 q = abs(v) - h + r;
    vec2 outside = max(q,0.0);
    float d = length(outside) + min(max(q.x,q.y),0.0) - r;
    vec2 n = max(q.x,q.y)>0.0 ? unit(outside) : (q.x>q.y ? vec2(1.,0.) : vec2(0.,1.));
    vec3 a = vec3(d,n*sign(v));
#ifdef NATIVE_GLASS
    // Smooth union with the facing cap. Each island paints up to the
    // midpoint of the six-pixel bar gap. The hit regions stay independent.
    float strength = v.x < 0.0 ? joins.x : joins.y;
    if (strength > 0.0 && abs(v.x) > h.x - 12.0) {
        float radius = v.x < 0.0 ? joins.z : joins.w;
        vec2 cap = vec2(abs(v.x)-h.x-6.0-radius, max(abs(v.y)-h.y+radius,0.0));
        vec3 other = vec3(length(cap)-radius, unit(cap)*sign(v));
        float k = max(0.001, 24.0*sat(strength));
        float weight = sat(0.5 + 0.5*(a.x-other.x)/k);
        a = mix(a,other,weight);
        a.x -= k*weight*(1.0-weight);
    }
    return a;
#else
    if (bubble.x<=0.0) return a;
    vec2 u = p - vec2(body.x+bubble.y+bubble.x, h.y);
    vec3 b = vec3(length(u)-bubble.x,unit(u));
    float k = max(0.001,bubble.z);
    float f = sat(0.5 + 0.5*(b.x-a.x)/k);
    vec3 m = mix(b,a,f);
    m.x -= k*f*(1.0-f);
    return m;
#endif
}

#ifndef NATIVE_GLASS
// All sampled materials share the preview's optical path. Composite transparent
// QML layers over their backing before shading and keep Qt's premultiplied alpha.
vec4 sampleGlass(vec2 p, vec2 bend, float depth, float fresnel) {
    vec2 base = region.xy + p;
    vec2 uv = (base + bend)/region.zw;
    vec2 split = bend*clamp(optics.y, 0.0, 0.1)/region.zw;
    vec4 sharp = texture(backdrop,uv);
    sharp.r = texture(backdrop,uv-split).r;
    sharp.b = texture(backdrop,uv+split).b;
    vec4 soft = texture(blurred,uv);
    float frost = optics.z*(0.12+0.88*smoothstep(0.024,0.227,depth));
    vec4 c = mix(sharp,soft,frost);
    c += (1.0-c.a)*backing;
    float face = smoothstep(0.0,0.19,depth);
    float lum = luma(c.rgb);
    c.rgb = mix(vec3(lum),c.rgb,1.11);
    c.rgb *= 1.0-optics.w*(0.36+0.82*smoothstep(0.18,0.95,lum))
                         *(0.47+0.53*face);
    c.rgb = mix(c.rgb,vec3(0.91,0.955,1.0)*c.a,(0.051+0.029*face)*finish.w);
    // A distant mirrored tap can duplicate a line even on the flat face.
    // Keep the soft highlight local, with zero parallax on the silhouette.
    vec2 reflection = (base + 0.5*bend)/region.zw;
    vec4 reflected = texture(blurred,reflection);
    reflected += (1.0-reflected.a)*backing;
    return mix(c,reflected,(0.07+0.30*fresnel)*exp(-depth*34.));
}

#endif

#ifdef NATIVE_GLASS
// The compositor supplies the background. Output only premultiplied light,
// absorption and shadow, so the real surface stays visible through the lens.
void main() {
    float pad = body.w;
    vec2 p = qt_TexCoord0 * (body.xy + 2.0*pad) - pad;
    vec3 surface = field(p);
    // Local compression under the pointer does not move labels or hit boxes.
    vec2 delta = (p-shine.xy)/36.0;
    float pressure = max(0.0, shine.z-1.0);
    if (pressure > 0.0) surface.x += 2.8*pressure*exp(-dot(delta,delta));
    float aa = max(fwidth(surface.x), 0.001);
    if ((joins.x > 0.0 && p.x < -3.0) || (joins.y > 0.0 && p.x >= body.x+3.0)) {
        fragColor = vec4(0.);
        return;
    }
    float mask = 1.0 - smoothstep(-0.65*aa, 0.65*aa, surface.x);
    vec4 shadow = vec4(0.0);
    if (mask < 1.0 && pad > 0.0) {
        float d = max(surface.x, 0.0);
        float castDistance = max(field(p - vec2(0.,0.285*pad)).x, 0.0);
        float a = 0.245*exp(-sq(castDistance/(0.45*pad))) + 0.11*exp(-d/1.35);
        a *= (1.0 - smoothstep(0.72*pad, pad, d))*finish.w;
        shadow = vec4(0.014,0.023,0.052,1.0)*a;
    }
    if (mask <= 0.0) {
        fragColor = shadow*qt_Opacity;
        return;
    }

    vec2 uv = p/body.xy;
    float depth = max(-surface.x, 0.0);
    // The optional compositor handles refraction. Keep the Qt film neutral
    // and increase absorption when the background is only blurred.
    if (material.x > 0.5) {
        float shoulder = smoothstep(0., 10., depth);
        float coverage = mix(0.06, 0.46, shoulder) * finish.w;
        coverage += (1.-material.y) * shoulder * (0.25 + 0.15*finish.w);
        vec3 ink = mix(vec3(0.98),vec3(0.025,0.03,0.05),smoothstep(0.35,0.65,profile.z));
        vec4 film = vec4(ink,1.) * coverage;
        float incidence = abs(dot(surface.yz, unit(vec2(0.58,0.82))));
        float line = 1. - smoothstep(0.85-0.55*aa,0.85+0.55*aa,depth);
        float gleam = exp(-sq((depth-1.6)/1.8)) * incidence;
        float sweep = (p.x + 0.28*(p.y-0.5*body.y))/body.x - finish.y;
        float glint = finish.z * exp(-sq(sweep/0.063));
        float reflection = 0.16*line*finish.x + (0.06+glint*3.)*gleam*shine.w;
        if (material.y > 0.5) {
            // Clear bevel, denser face under labels. Let Niri bend the scene.
            float face = smoothstep(3., 15., depth);
            float absorption = mix(0.035, 0.59 + 0.09*sq(1.-uv.y), face) * finish.w;
            film = vec4(ink, 1.) * absorption;
            // Opposing highlights taper along the straight edges.
            float key = sat(dot(surface.yz, unit(vec2(-0.48,-0.88))));
            float bounce = sat(dot(surface.yz, unit(vec2(0.78,0.63))));
            float light = key*sq(1.-uv.x*0.85) + bounce*sq(0.18+0.82*uv.y);
            float cursor = finish.z > 0. ? shine.z*exp(-dot(delta,delta)*0.16) : 0.;
            reflection = line * (0.10 + 0.34*light) * finish.x
                       + gleam * (0.12*light + 0.24*cursor + 3.*glint) * shine.w;
        }
        film = mix(film, vec4(1.), sat(reflection));
        fragColor = mix(shadow,film,mask)*qt_Opacity;
        return;
    }
    float panel = smoothstep(46.0, 170.0, min(body.x,body.y));
    float bevel = max(1.0, min(body.z, 0.28*profile.x));
    float t = sat(depth/bevel);
    // Keep contrast with the foreground even over bright backgrounds. The
    // thicker center absorbs more light than the clear, curved shoulder.
    float density = finish.w * mix(0.49,0.58,panel);
    float absorption = density * (0.74 + 0.26*smoothstep(0.0,0.80,t));
    vec3 medium = mix(vec3(0.94,0.96,1.0), vec3(0.018,0.028,0.062), smoothstep(0.30,0.70,profile.z));
    vec4 glass = mix(tint, vec4(medium,1.0), absorption);

    vec2 toLight = (shine.xy-p) / mix(60.,155.,panel);
    float cursor = shine.z > 0.0 ? shine.z * exp(-dot(toLight,toLight)) : 0.0;
    float sweep = (p.x + 0.28*(p.y-0.5*body.y))/body.x - finish.y;
    float glint = finish.z > 0.0 ? finish.z * exp(-sq(sweep/0.063)) : 0.0;
    // Wide, diffuse light on the face. The cursor reflection stays local.
    float face = 0.036*sq(sat(1.0-uv.y)) + 0.072*cursor + 0.42*glint;
    glass = mix(glass, vec4(1.), sat(face*shine.w));

    // The lens normal rotates from vertical at the rim to flat on the face.
    // Two opposing strip lights break up the outline on long straight edges.
    if (t < 1.0) {
        vec2 n = surface.yz;
        vec2 dir = unit(vec2(-0.62,-0.79) + 0.52*cursor*toLight);
        float facing = dot(n,dir);
        float along = dot(uv-0.5,vec2(0.92,0.78));
        float alignment = sat(abs(0.66*facing - 0.72*along));
        float lights = smoothstep(0.18,1.0,alignment);
        float grazing = sq(1.-t);
        // z component of the reflection of a head-on view ray.
        float reflected = 1.0-2.0*sq(grazing);
        float band = exp(-sq((reflected+0.19)/0.40));
        float pool = exp(-sq((reflected-0.70)/0.27));
        float aperture = 1.0-smoothstep(0.42,0.84,t);
        // A narrow dark return and a broader internal reflection. At the
        // unlit end the return is stronger, giving a clear edge on pale surfaces.
        float shade = (0.27 - 0.09*lights)*exp(-sq((t-0.17)/0.145))*finish.w;
        glass = mix(glass, vec4(0.005,0.012,0.035,1.), shade);
        float light = (0.18*band + 0.063*pool + 0.09*grazing)*(0.24+0.76*lights);
        light += (cursor*0.55+glint*3.)*grazing;
        glass = mix(glass, vec4(0.87,0.95,1.,1.), sat(light*shine.w*aperture));

        // The opposite rim catches a wider, softer reflection inside the
        // bevel. Focus it on the bends, leaving the middle of the face clear.
        float corner = abs(2.0*n.x*n.y);
        float bounce = pool * (1.-lights) * (0.055+0.13*corner);
        glass = mix(glass, vec4(0.78,0.92,1.,1.), bounce*shine.w*aperture);

        // A narrow glint with explicit coverage at fractional output scales.
        float width = mix(0.81,1.16,lights)*max(1.,profile.w);
        float line = 1.0 - smoothstep(width-0.6*aa,width+0.6*aa,depth);
        float spec = (0.25 + 0.68*lights + 0.52*cursor)*line*finish.x;
        glass = mix(glass, vec4(1.), sat(spec*aperture));
        if (rim.r!=rim.g || rim.g!=rim.b)
            glass = mix(glass, rim+(1.-rim.a)*glass, line*finish.x);
    }
    vec4 top = glow * (0.24*exp(-max(0.,p.y)/min(16.,profile.x*0.22)));
    glass = top+(1.-top.a)*glass;
    fragColor = mix(shadow,glass,mask)*qt_Opacity;
}
#else
void main() {
    float h = profile.x;
    vec2 p = qt_TexCoord0 * (vec2(bubble.w,body.y) + 2.0*body.w) - body.w;
    vec3 surface = field(p);
    float aa = max(fwidth(surface.x),0.001);
    float mask = 1.0-smoothstep(-0.65*aa,0.65*aa,surface.x);
    vec4 under = vec4(0.);
    if (body.w>0.0 && mask<1.0) {
        float ds = field(p-vec2(0.,h*0.102)).x;
        float shadow = 0.225*exp(-sq(max(ds,0.)/(0.150*h)))
                     + 0.085*exp(-max(surface.x,0.)/(0.032*h));
        under = vec4(vec3(0.024,0.035,0.09)*shadow,shadow);
    }
    if (mask<=0.) {
        fragColor = under*qt_Opacity;
        return;
    }

    // Trace the curved shoulder with Snell's law. Keep the unnormalized
    // gradient at the neck to soften the transition as the two shapes meet.
    float inside = max(0.,-surface.x)/h;
    vec2 n = unit(surface.yz);
    // Keep the curved part within the corner radius. Beyond the arc center
    // the nearest edge changes abruptly and its normal is no longer unique.
    float bevel = min(0.315*h, max(1.0, body.z));
    float t = sat(-surface.x / bevel);
    float z = 1.0 - t;
    float slope = z*z*inversesqrt(max(0.0005,1.0-z*z*z));
    vec3 N = normalize(vec3(surface.yz*slope,1.0));
    vec3 ray = refract(vec3(0.,0.,-1.),N,1.0/1.49);
    // The path through the glass starts at zero at the rim. The refracted
    // slope goes to zero at the flat face. For this profile and IOR the
    // steepest fall of t * |ray.xy / ray.z| is ~0.117 per unit t. Even
    // with 10% dispersion, 6.4 * 1.1 * 0.117 < 1 keeps samples in order.
    float path = min(max(optics.x, 0.0) * 1.6, bevel * 6.4) * t;
    vec2 bend = ray.xy / max(-ray.z,0.2) * path;
    float fresnel = 0.035 + 0.965*pow(max(0.,1.0-N.z),3.0);
    bool textured = profile.z>0.5;
    vec4 glass = tint;
    if (textured)
        glass = sampleGlass(p,bend,inside,fresnel);

    float edge = exp(-inside*34.);
    float occlusion = 0.285*exp(-sq((inside-0.036)/0.028))*finish.x;
    glass = mix(glass,vec4(0.,0.,0.,1.),occlusion);

    vec2 delta = (p-shine.xy)/h;
    float energy = shine.z*exp(-dot(delta,delta)*1.25);
    vec2 dir = unit(vec2(-0.49,-0.87)+shine.z*0.33*unit(-delta));
    float axial = dot(n,dir);
    float lobe = pow(abs(axial),4.0);
    float skim = pow(abs(dot(n,unit(vec2(0.94,-0.34)))),12.0);
    float d = surface.x;
    float border = 1.0-smoothstep(0.002*h,0.0085*h*max(1.,profile.w)+0.45*aa,-d);
    float thread = exp(-sq((inside-0.012)/0.0045));
    float reflection = 0.13*exp(-sq((inside-0.056)/0.020)) * (0.25+0.75*lobe);
    float contour = (0.12+0.94*lobe+0.40*skim)*border + (0.05+0.41*lobe)*thread;
    float glare = contour*finish.x + (0.18+0.26*lobe+0.27*skim)*edge*shine.w;
    glare += shine.w*(reflection + 0.13*pow(max(0.,-n.y),4.)*exp(-inside*9.));
    glare += shine.w*energy*(0.14+0.63*exp(-inside*12.));
    glare += shine.w*0.06*pow(abs(n.y),3.)*exp(-sq((inside-0.058)/0.052));
    if (finish.z>0.) {
        float sweep = (p.x+0.28*(p.y-0.5*body.y))/body.x - finish.y;
        glare += shine.w*finish.z*exp(-sq(sweep/0.063));
    }
    glass = mix(glass,vec4(1.),sat(glare));
    vec3 caustic = vec3(0.122,0.141,0.160)*pow(abs(axial),14.0)*edge
                 + vec3(0.022,0.032,0.039)*(1.0-smoothstep(0.04,0.34,inside));
    caustic *= shine.w;
    glass.rgb += caustic;
    glass.a += (1.0-glass.a)*caustic.b;

    // Colored notification edges and media accents remain visible without
    // flattening the directional highlights with a second white outline.
    if (rim.r!=rim.g || rim.g!=rim.b)
        glass = mix(glass,rim+(1.-rim.a)*glass,border*finish.x);
    if (!textured || glow.r!=glow.g || glow.g!=glow.b) {
        vec4 top = glow*(0.32*exp(-max(0.,p.y)/min(16.,h*0.22)));
        glass = top+(1.-top.a)*glass;
    }
    glass.rgb = clamp(glass.rgb,vec3(0.),vec3(glass.a));
    fragColor = mix(under,glass,mask)*qt_Opacity;
}
#endif
