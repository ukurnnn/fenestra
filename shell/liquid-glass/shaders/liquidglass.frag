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
    vec2 material;   // chrome=0/panel=1/nested=2, verified compositor backing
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
// The compositor supplies the background. Output one premultiplied film:
// a rounded optical shoulder, internal return and two directional lights.
// No refraction is claimed or emulated here; native backdrop geometry is
// independent of this SDF. Text remains on the flat, contrast-bounded face.
void main() {
    float pad = body.w;
    vec2 p = qt_TexCoord0 * (body.xy + 2.0*pad) - pad;
    vec3 surface = field(p);
    float aa = max(fwidth(surface.x), 0.001);
    if ((joins.x > 0.0 && p.x < -3.0) || (joins.y > 0.0 && p.x >= body.x+3.0)) {
        fragColor = vec4(0.);
        return;
    }
    float mask = 1.0 - smoothstep(-0.65*aa, 0.65*aa, surface.x);
    vec4 shadow = vec4(0.0);
    if (mask < 1.0 && pad > 0.0) {
        float d = max(surface.x,0.0);
        float castDistance = max(field(p - vec2(0.,0.22*pad)).x,0.0);
        float a = (0.20*exp(-sq(castDistance/(0.48*pad))) + 0.13*exp(-d/1.5))
                 * (1.-smoothstep(0.70*pad,pad,d))*finish.w;
        shadow = vec4(0.012,0.018,0.034,1.0)*a;
    }
    if (mask <= 0.0) {
        fragColor = shadow*qt_Opacity;
        return;
    }

    bool panel = material.x > 0.5 && material.x < 1.5;
    bool inner = material.x > 1.5;
    bool backed = material.y > 0.5 && !inner;
    vec2 size = max(body.xy, vec2(1.));
    vec2 uv = clamp(p/size,vec2(0.),vec2(1.));
    float depth = max(-surface.x,0.0);
    float bevel = min(min(size.x,size.y)*0.20,
                    min(max(2.5,body.z*0.52+1.), inner ? 3.2 : panel ? 11.0 : 7.5));
    bevel = max(1.,bevel);
    float t = sat(depth/bevel);
    vec4 glass = tint; // already premultiplied by Qt

    // Reveal the compositor's bent rays only in the curved shoulder.
    // The full face behind labels is the exact QML contrast-bounded pigment.
    // Never lower the opacity in unverified/no-sampler paths. Nested cards
    // are thin optical films rather than an additional pane of back glass.
    if (backed && (profile.w > 0. || shine.w > 0.)) {
        float face = smoothstep(0.25,1.0,t);
        float density = sat((finish.w-0.5)*2.);
        float lip = panel ? mix(0.10,0.38,density) : mix(0.22,0.50,density);
        glass *= mix(lip,1.0,face);
    }

    if (t < 1.0 && (shine.w > 0. || finish.x > 0.)) {
        vec2 n = unit(surface.yz);
        float lobe1 = sat(dot(n,unit(vec2(-0.55,-0.83))));
        float lobe2 = sat(dot(n,unit(vec2(0.77,0.64))));
        // Large softbox reflections taper along long edges, with a second
        // offset strip on the opposite corner; not a uniform white border.
        float key = lobe1 * sq(1.-0.87*uv.x) * (1.-0.30*uv.y);
        float bounce = lobe2 * sq(0.14+0.86*uv.x) * (0.36+0.64*uv.y);
        float light = sat(1.42*key + 1.42*bounce);

        vec2 delta = (p-shine.xy)/mix(44.,125.,panel ? 1. : 0.);
        float cursor = max(0.,shine.z)*exp(-dot(delta,delta));
        float sweep = (uv.x+0.23*(uv.y-0.5)) - finish.y;
        float glint = finish.z > 0.0 ? finish.z*exp(-sq(sweep/0.075)) : 0.;

        // A rounded bevel's optical normal rotates into the flat face.
        // Its Fresnel response, narrow dark return and wider lit inner lip
        // produce actual depth without tinting the text-bearing center.
        float grazing = sq(1.-t);
        vec3 N = normalize(vec3(n*(2.2*grazing),1.));
        float fresnel = 0.035 + 0.965*sq(1.-N.z)*(1.-N.z);
        float glancing = sq(sat(dot(N,vec3(-0.36,-0.54,0.76))));
        float ridge = exp(-sq((t-0.39)/0.22));
        float returnBand = exp(-sq((t-0.16)/0.13));

        float darkGain = profile.z > 0.5 ? 0.10 : 0.22;
        float darkReturn = (darkGain+0.12*(1.-light)) * returnBand
                         * (inner ? 0.54 : 1.) * max(finish.x,0.50*shine.w);
        glass = mix(glass,vec4(0.008,0.014,0.027,1.),sat(darkReturn));
        float innerLip = (0.07+0.17*light+0.04*glancing)*ridge + 0.18*fresnel*light;
        innerLip += (0.10*cursor+0.72*glint)*grazing;
        innerLip *= inner ? 0.42 : 1.;
        glass = mix(glass,vec4(0.91,0.96,1.,1.),sat(innerLip*shine.w));

        // Hairline glints use logical-pixel width and derivative AA so the
        // same curve remains stable at fractional scales. A light and dark
        // return are paired for edges on either background polarity.
        float width = max(0.,profile.w)*mix(0.74,1.26,light);
        float line = profile.w > 0.
            ? 1.-smoothstep(width-0.60*aa,width+0.60*aa,depth) : 0.;
        float shoulderLight = (0.20+0.70*light+0.19*cursor+0.68*glint)
                            * line * finish.x * (inner ? 0.55 : 1.);
        glass = mix(glass,vec4(1.),sat(shoulderLight));
        if (rim.r!=rim.g || rim.g!=rim.b)
            glass = mix(glass,rim+(1.-rim.a)*glass,line*finish.x*(1.-0.45*light));
        vec4 reflection = glow*(0.62*ridge*(0.25+0.75*light)*(inner ? 0.36 : 1.));
        glass = reflection+(1.-reflection.a)*glass;
    }
    glass.rgb = clamp(glass.rgb,vec3(0.),vec3(glass.a));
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
