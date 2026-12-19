#if __RESHADE__ < 50900
#error FlexAgX requires ReShade 5.9.0 or newer (storage images with tex2Dfetch reads).
#endif

#if __RENDERER__ < 0xb000 || (__RENDERER__ >= 0x10000 && __RENDERER__ < 0x14300)
#error FlexAgX requires D3D11, D3D12, OpenGL 4.3 or Vulkan.
#endif

texture2D FA_BackBuffer : COLOR;

#ifndef BUFFER_COLOR_SPACE
#define BUFFER_COLOR_SPACE 1
#endif

#if BUFFER_COLOR_SPACE == 2 || BUFFER_COLOR_SPACE == 3 || BUFFER_COLOR_SPACE == 4
    #define FA_HDR_BYPASS 1
#endif

sampler2D FA_BackBufferSampler
{
    Texture = FA_BackBuffer;
    MinFilter = POINT; MagFilter = POINT; MipFilter = POINT;
    AddressU = CLAMP; AddressV = CLAMP;
    SRGBTexture = false;
};

void FA_FullscreenVS(uint id : SV_VertexID, out float4 position : SV_Position, out float2 texcoord : TEXCOORD0)
{
    texcoord.x = (id == 2) ? 2.0 : 0.0;
    texcoord.y = (id == 1) ? 2.0 : 0.0;
    position = float4(texcoord * float2(2.0, -2.0) + float2(-1.0, 1.0), 0.0, 1.0);
}

#ifdef FA_HDR_BYPASS

float4 FA_PassThroughPS(float4 position : SV_Position, float2 texcoord : TEXCOORD0) : SV_Target
{
    return tex2D(FA_BackBufferSampler, texcoord);
}

technique FlexAgX
{
    pass FlexAgX_PassThroughPass
    {
        VertexShader = FA_FullscreenVS;
        PixelShader = FA_PassThroughPS;
        VertexCount = 3;
    }
}

#else

uniform int InputEncoding <
    ui_category = "Main";
    ui_label = "Game Colour Curve";
    ui_type = "combo";
    ui_items = "sRGB\0Gamma 2.2\0";
    ui_tooltip = "The brightness curve your game uses. Most games use sRGB. Set it wrong and Auto White Balance gets a little less accurate.";
> = 0;

uniform int OutputEncoding <
    ui_category = "Main";
    ui_label = "Monitor Colour Curve";
    ui_type = "combo";
    ui_items = "sRGB\0Gamma 2.2\0";
    ui_tooltip = "The brightness curve your monitor uses. Leave on sRGB unless you know yours differs.";
> = 0;

uniform float OverallStrength <
    ui_category = "Main";
    ui_label = "Strength";
    ui_type = "slider";
    ui_min = 0.0; ui_max = 100.0; ui_step = 1.0;
    ui_units = "%";
    ui_tooltip = "How strong the effect is. 0% turns it off.";
> = 100.0;

uniform bool Dithering <
    ui_category = "Main";
    ui_label = "Dithering";
    ui_tooltip = "Adds faint noise to smooth gradients to hide colour banding.";
> = true;

uniform float BrightnessOffset <
    ui_category = "Brightness";
    ui_label = "Brightness Offset";
    ui_type = "slider";
    ui_min = -3.0; ui_max = 3.0; ui_step = 0.05;
    ui_units = " EV";
    ui_tooltip = "Manually brightens or darkens the image on top of automatic exposure. Positive brightens, negative darkens. 0 EV means no change.";
> = 0.0;

uniform bool AutoHighlightKnee <
    ui_category = "Highlights and Shadows";
    ui_label = "Auto Highlights";
    ui_tooltip = "Automatically sets where bright areas start to soften, based on the scene.";
> = true;

uniform float HighlightKnee <
    ui_category = "Highlights and Shadows";
    ui_label = "Highlight Start";
    ui_type = "slider";
    ui_min = 0.40; ui_max = 0.55; ui_step = 0.01;
    ui_tooltip = "Where bright areas start to soften toward white. Lower softens more of the brights. Only used when Auto Highlights is off.";
> = 0.50;

uniform float ShadowPreservation <
    ui_category = "Highlights and Shadows";
    ui_label = "Shadow Detail";
    ui_type = "slider";
    ui_min = 0.0; ui_max = 100.0; ui_step = 1.0;
    ui_units = "%";
    ui_tooltip = "Stops dark areas from turning flat black. 0% turns it off.";
> = 100.0;

uniform float HueRestoration <
    ui_category = "Colour";
    ui_label = "Hue Stability";
    ui_type = "slider";
    ui_min = 0.0; ui_max = 100.0; ui_step = 1.0;
    ui_units = "%";
    ui_tooltip = "Stops colours from shifting hue, including muted ones. 0% turns it off.";
> = 100.0;

uniform float GamutRolloffStart <
    ui_category = "Colour";
    ui_label = "Vivid Colour Softening";
    ui_type = "slider";
    ui_min = 0.60; ui_max = 0.95; ui_step = 0.01;
    ui_tooltip = "How early very vivid colours are pulled back to fit the screen. Lower softens more.";
> = 0.80;

uniform float ColorTemp <
    ui_category = "Colour";
    ui_label = "Colour Temperature";
    ui_type = "slider";
    ui_min = 2000.0; ui_max = 12000.0; ui_step = 50.0;
    ui_units = " K";
    ui_tooltip = "Makes the image warmer or cooler. 6500 K is neutral; lower is warmer, higher is cooler. Disabled while Auto White Balance is on.";
> = 6500.0;

uniform bool AutoWhiteBalance <
    ui_category = "Colour";
    ui_label = "Auto White Balance";
    ui_tooltip = "Automatically estimates the colour of the scene's lighting and removes it. Turns off the Colour Temperature slider. Changes fade in smoothly, without flicker. Aggressiveness sets how strong the correction is.";
> = false;

uniform float AWBAggressiveness <
    ui_category = "Colour";
    ui_label = "Aggressiveness";
    ui_type = "slider";
    ui_min = 0.0; ui_max = 1.0; ui_step = 0.01;
    ui_tooltip = "How strongly Auto White Balance corrects colour. 0 keeps the original colour, tints included. 1 removes even strong colour casts. Only works when Auto White Balance is on.";
> = 0.70;

uniform float frametime < source = "frametime"; >;

#define _FA_LOG_MIN (-12.47393)
#define _FA_LOG_MAX (4.026069)
#define _FA_LOG_RANGE (16.499999)
#define _FA_DISPLAY_GAMMA (2.4)
#define _FA_EGREY_SRGB (-2.538048)
#define _FA_EGREY_GAMMA22 (-2.786040)
#define _FA_KNEE_MIN (0.40)
#define _FA_KNEE_MAX (0.55)
#define _FA_KNEE_TAIL_MAX_EV (2.0)

#define _FA_KNEE_E90_LO (-6.0)
#define _FA_KNEE_E90_HI (0.0)
#define _FA_U_B (0.05126)
#define _FA_LUT_SIZE (1024)
#define _FA_LUT_DOMAIN (1.0)
#define _FA_GAIN_LIMIT (3.0)
#define _FA_HIST_BINS (256)
#define _FA_HIST_WEIGHT_SCALE (64.0)
#define _FA_HIST_WEIGHT_FALLOFF (0.85)

#define _FA_AE_TAU_HIST (0.30)
#define _FA_AE_TAU_BRIGHT (0.40)
#define _FA_AE_TAU_DARK (1.20)
#define _FA_AE_DEADBAND (0.03)
#define _FA_AE_RATE (3.0)
#define _FA_AE_RATE_CUT (9.0)
#define _FA_AE_CUT_DIST (0.22)
#define _FA_AE_CUT_CONFIRM (0.12)
#define _FA_AE_CUT_BOOST_TAU (0.55)
#define _FA_AE_CUT_SNAP (0.80)
#define _FA_AE_KNEE_TAU (0.60)
#define _FA_AE_MIN_T (64)
#define _FA_AE_EV_LIMIT (1.5)
#define _FA_AE_CLIP_LO (0.012)
#define _FA_AE_CLIP_HI (0.12)
#define _FA_AE_KEY_DARK_BIAS (0.60)
#define _FA_AE_KEY_DARK_LO (-9.0)
#define _FA_AE_KEY_DARK_HI (-4.0)
#define _FA_AE_KEY_BRIGHT_BIAS (0.35)
#define _FA_AE_KEY_BRIGHT_LO (0.0)
#define _FA_AE_KEY_BRIGHT_HI (3.0)
#define _FA_AE_TOP_HEADROOM (0.75)
#define _FA_AE_TOP_PULL (0.60)
#define _FA_AE_TOP_TAU (0.50)
#define _FA_AE_TOP_TAU_CUT (0.10)
#define _FA_AE_DARK_GATE_LO (-11.5)
#define _FA_AE_DARK_GATE_HI (-8.5)
#define _FA_AE_P_MID (0.50)
#define _FA_AE_P_HIGH (0.90)
#define _FA_AE_P_TOP (0.995)
#define _FA_CLIP_MAX (0.985)
#define _FA_SHOULDER_MAX_CODE_SLOPE (2.0)
#define _FA_SHOULDER_MIN_JOIN (0.10)
#define _FA_SHOULDER_SLOPE_SAMPLES (256)
#define _FA_SHOULDER_JOIN_SEARCH_STEPS (10)
#define _FA_WB_CHROMA_MAX (0.20)
#define _FA_WB_CHROMA_EXCESS (0.3)
#define _FA_FULLRAMP_GUARD_MULT (3.0)
#define _FA_FULLRAMP_MIN_REF (0.5)
#define _FA_FULLRAMP_MIN_REF_CODE (4.0)
#if BUFFER_COLOR_BIT_DEPTH == 8
#define _FA_VALIDATION_CODES (256)
#else
#define _FA_VALIDATION_CODES (1024)
#endif
#define _FA_PI (3.14159265358979323846)
#define _FA_TWO_PI (6.28318530717958647692)
#define _FA_LN2 (0.6931471805599453)

#define _FA_EPS_LUMA (1.0e-4)
#define _FA_EPS_RATIO (1.0e-6)

#define _FA_AWB_TILE (8)
#define _FA_AWB_TREADS (16)
#define _FA_AWB_GSIZE (_FA_AWB_TREADS * _FA_AWB_TILE)
#define _FA_AWB_GX (((BUFFER_WIDTH) + _FA_AWB_GSIZE - 1) / _FA_AWB_GSIZE)
#define _FA_AWB_GY (((BUFFER_HEIGHT) + _FA_AWB_GSIZE - 1) / _FA_AWB_GSIZE)
#define _FA_AWB_RED_SLOTS (256)
#define _FA_AWB_DARK_MIN (0.0015)
#define _FA_AWB_BRIGHT_MIN (0.50)
#define _FA_AWB_CLIP_MAX (0.985)
#define _FA_AWB_GAIN_LIMIT_LOG (0.3364722366212129)
#define _FA_AWB_GAIN_LIMIT_HI (0.5306282510621704)
#define _FA_AWB_CUT_CHROMA (0.06)
#define _FA_AWB_CUR_TAU (1.0)
#define _FA_AWB_CUT_TAU (0.45)
#define _FA_AWB_MAX_RATE (0.18)
#define _FA_AWB_CUT_RATE (0.45)
#define _FA_AWB_TARGET_TAU (0.50)
#define _FA_AWB_TARGET_RATE (0.30)
#define _FA_AWB_CUT_BOOST_TAU (0.70)
#define _FA_AWB_DEADBAND (0.004)
#define _FA_AWB_CONF_TAU (0.35)
#define _FA_AWB_HOLD_SECONDS (8.0)
#define _FA_AWB_RELAX_RATE (0.03)
#define _FA_AWB_AGREEMENT_SIGMA (0.15)
#define _FA_AWB_E1_CAP (0.5)
#define _FA_AWB_EDGE_MIN (0.02)
#define _FA_AWB_PLAUS_CHROMA_LO (0.50)
#define _FA_AWB_PLAUS_CHROMA_HI (1.10)
#define _FA_AWB_SPREAD_MIN (0.01)
#define _FA_AWB_E2_MIN (6.0)
#define _FA_AWB_E2_FULL (48.0)
#define _FA_AWB_E3_MIN (10.0)
#define _FA_AWB_E3_FULL (64.0)
#define _FA_AWB_SOLO_DISCOUNT (0.85)

static const float3 FA_LUMA = float3(0.2126, 0.7152, 0.0722);

texture2D FA_Hist
{
    Width = _FA_HIST_BINS + 3; Height = 1; Format = R32U;
};
storage2D<uint> FA_HistStorage { Texture = FA_Hist; };

texture2D FA_HistPrev
{
    Width = _FA_HIST_BINS; Height = 2; Format = R32F;
};
storage2D FA_HistPrevStorage { Texture = FA_HistPrev; };

texture2D FA_State
{
    Width = 3; Height = 1; Format = RGBA32F;
};
storage2D FA_StateStorage { Texture = FA_State; };

texture2D FA_LUT
{
    Width = _FA_LUT_SIZE; Height = 1; Format = R32F;
};
storage2D FA_LUTStorage { Texture = FA_LUT; };

sampler2D FA_LUTSampler
{
    Texture = FA_LUT;
    MinFilter = POINT; MagFilter = POINT; MipFilter = POINT;
    AddressU = CLAMP; AddressV = CLAMP;
};

texture2D FA_WB
{
    Width = 1; Height = 1; Format = RGBA32F;
};
storage2D FA_WBStorage { Texture = FA_WB; };
sampler2D FA_WBSampler
{
    Texture = FA_WB;
    MinFilter = POINT; MagFilter = POINT; MipFilter = POINT;
    AddressU = CLAMP; AddressV = CLAMP;
};

texture2D FA_AwbGroups
{
    Width = _FA_AWB_GX * 5; Height = _FA_AWB_GY; Format = RGBA32F;
};
storage2D FA_AwbGroupsStorage { Texture = FA_AwbGroups; };

texture2D FA_AwbState
{
    Width = 4; Height = 1; Format = RGBA32F;
};
storage2D FA_AwbStateStorage { Texture = FA_AwbState; };

texture2D FA_B
{
    Width = BUFFER_WIDTH; Height = BUFFER_HEIGHT; Format = RGBA16F;
};
sampler2D FA_BSampler
{
    Texture = FA_B;
    MinFilter = LINEAR; MagFilter = LINEAR; MipFilter = LINEAR;
    AddressU = CLAMP; AddressV = CLAMP;
};
storage2D FA_BStorage { Texture = FA_B; };

groupshared uint  FA_HistSh[_FA_HIST_BINS];
groupshared float FA_SmSh[_FA_HIST_BINS];
groupshared float FA_RefSh[_FA_HIST_BINS];
groupshared uint  FA_T;
groupshared float FA_LutSh[_FA_LUT_SIZE];
groupshared float FA_LutNat[_FA_LUT_SIZE];
groupshared int   FA_StateFail;
groupshared float FA_StateGain;
groupshared float FA_StateJoin;

groupshared uint FA_P1Bins[_FA_HIST_BINS];
groupshared uint FA_P1Valid;
groupshared uint FA_P1Bright;
groupshared uint FA_P1Samples;
groupshared int  FA_UpdateHistRef;
groupshared float4 FA_AwbRed[_FA_AWB_RED_SLOTS];
groupshared float3 FA_AwbMu;
groupshared float3 FA_AwbMuInit;
groupshared float  FA_AwbMuW0;

float FA_SRGBDecode1(float c)
{
    c = max(c, 0.0);
    return (c <= 0.04045) ? (c / 12.92) : pow((c + 0.055) / 1.055, 2.4);
}

float FA_SRGBEncode1(float l)
{
    return (l <= 0.0031308) ? (12.92 * l) : (1.055 * pow(max(l, 0.0), 1.0 / 2.4) - 0.055);
}

float FA_GammaDecode1(float c) { return pow(max(c, 0.0), 2.2); }
float FA_GammaEncode1(float l) { return pow(max(l, 0.0), 1.0 / 2.2); }

float FA_InputDecode1(float c)  { return (InputEncoding == 0) ? FA_SRGBDecode1(c) : FA_GammaDecode1(c); }
float FA_InputEncode1(float l)  { return (InputEncoding == 0) ? FA_SRGBEncode1(l) : FA_GammaEncode1(l); }
float FA_OutputEncode1(float l) { return (OutputEncoding == 0) ? FA_SRGBEncode1(l) : FA_GammaEncode1(l); }

float3 FA_Decode(float3 c)
{
    return float3(FA_InputDecode1(c.r), FA_InputDecode1(c.g), FA_InputDecode1(c.b));
}

float3 FA_Encode(float3 c)
{
    return float3(FA_OutputEncode1(c.r), FA_OutputEncode1(c.g), FA_OutputEncode1(c.b));
}

float3 FA_Sanitize(float3 c)
{
    return max(c, 0.0);
}

bool FA_Finite1(float v)
{
    return (v > -1.0e30) && (v < 1.0e30);
}

float FA_AgxPolynomial(float x)
{
    float x2 = x * x;
    float x3 = x2 * x;
    float x4 = x3 * x;
    float x5 = x4 * x;
    float x6 = x5 * x;
    return 15.5 * x6 - 40.14 * x5 + 31.96 * x4 - 6.868 * x3 + 0.4298 * x2 + 0.1191 * x - 0.00232;
}

float FA_DisplayGamma()
{
    return (OutputEncoding == 0) ? _FA_DISPLAY_GAMMA : 2.2;
}

float FA_NW()
{
    return pow(max(FA_AgxPolynomial(1.0), 0.0), FA_DisplayGamma());
}

float FA_Dn(float s)
{
    if (s <= 0.0) return 0.0;
    float xs = clamp((log2(s) - _FA_LOG_MIN) / _FA_LOG_RANGE, 0.0, 1.0);
    return pow(max(FA_AgxPolynomial(xs), 0.0), FA_DisplayGamma()) / FA_NW();
}

float FA_Native(float u, float gain)
{
    if (u <= 0.0) return 0.0;
    return FA_Dn(gain * u);
}

float FA_PolyDeriv(float x)
{
    float x2 = x * x;
    float x3 = x2 * x;
    float x4 = x3 * x;
    float x5 = x4 * x;
    return 93.0 * x5 - 200.7 * x4 + 127.84 * x3 - 20.604 * x2 + 0.8596 * x + 0.1191;
}

float FA_DnDeriv(float s)
{
    if (s <= exp2(_FA_LOG_MIN) || s >= exp2(_FA_LOG_MAX)) return 0.0;
    float xs = (log2(s) - _FA_LOG_MIN) / _FA_LOG_RANGE;
    float p = max(FA_AgxPolynomial(xs), 0.0);
    float g = FA_DisplayGamma();
    return (g * pow(p, g - 1.0) * FA_PolyDeriv(xs))
         / (s * _FA_LN2 * _FA_LOG_RANGE * FA_NW());
}

float FA_NativeSlope(float u, float gain)
{
    if (u <= 0.0) return 0.0;
    return gain * FA_DnDeriv(gain * u);
}

float FA_Hermite(float x, float x0, float x1, float y0, float y1, float m0, float m1)
{
    float dx = x1 - x0;
    float t = (x - x0) / dx;
    float t2 = t * t;
    float t3 = t2 * t;
    return (2.0 * t3 - 3.0 * t2 + 1.0) * y0
         + (t3 - 2.0 * t2 + t) * dx * m0
         + (-2.0 * t3 + 3.0 * t2) * y1
         + (t3 - t2) * dx * m1;
}

float FA_HermiteDeriv(float x, float x0, float x1, float y0, float y1, float m0, float m1)
{
    float dx = x1 - x0;
    float t = (x - x0) / dx;
    float t2 = t * t;
    return ((6.0 * t2 - 6.0 * t) * y0
         + (3.0 * t2 - 4.0 * t + 1.0) * dx * m0
         + (-6.0 * t2 + 6.0 * t) * y1
         + (3.0 * t2 - 2.0 * t) * dx * m1) / dx;
}

float FA_BaseCurve(float u, float gain)
{
    float n = FA_Native(u, gain);
    if (u < _FA_U_B)
    {
        float nb = FA_Native(_FA_U_B, gain);
        float secant = nb / _FA_U_B;
        float db = FA_NativeSlope(_FA_U_B, gain);

        float m0 = min(1.0, 3.0 * secant);
        float m1 = min(db, 3.0 * secant);
        float toe = FA_Hermite(u, 0.0, _FA_U_B, 0.0, nb, m0, m1);
        n = lerp(n, toe, ShadowPreservation / 100.0);
    }
    return n;
}

float FA_BaseCurveSlope(float u, float gain)
{
    if (u <= 0.0) return 0.0;
    float alpha = ShadowPreservation / 100.0;
    if (alpha <= 0.0 || u >= _FA_U_B) return FA_NativeSlope(u, gain);

    float nb = FA_Native(_FA_U_B, gain);
    float secant = nb / _FA_U_B;
    float db = FA_NativeSlope(_FA_U_B, gain);
    float m0 = min(1.0, 3.0 * secant);
    float m1 = min(db, 3.0 * secant);
    float nativeDeriv = FA_NativeSlope(u, gain);
    float toeDeriv = FA_HermiteDeriv(u, 0.0, _FA_U_B, 0.0, nb, m0, m1);
    return lerp(nativeDeriv, toeDeriv, alpha);
}

float FA_ResolveKneeJoin(float uK, float gain)
{
    uK = min(uK, 0.85);
    float y0 = FA_BaseCurve(uK, gain);
    float slope0 = FA_BaseCurveSlope(uK, gain);
    float secantH = (1.0 - y0) / max(1.0 - uK, _FA_EPS_RATIO);
    if (slope0 > 3.0 * secantH && uK < 0.85)
    {
        float lo = uK;
        float hi = 0.85;
        for (int joinIter = 0; joinIter < 24; ++joinIter)
        {
            float mid = 0.5 * (lo + hi);
            float ym = FA_BaseCurve(mid, gain);
            float sm = FA_BaseCurveSlope(mid, gain);
            float sc = (1.0 - ym) / max(1.0 - mid, _FA_EPS_RATIO);
            if (sm > 3.0 * sc) lo = mid; else hi = mid;
        }
        uK = hi;
    }
    return uK;
}

void FA_ShoulderTangents(float gain, float uK, out float y0, out float m0)
{
    y0 = FA_BaseCurve(uK, gain);
    float slope0 = FA_BaseCurveSlope(uK, gain);
    float secantH = (1.0 - y0) / max(1.0 - uK, _FA_EPS_RATIO);
    m0 = clamp(slope0, 0.0, 3.0 * secantH);
}

float FA_ComposedCurveEx(float u, float gain, float uK, float y0, float m0)
{
    if (u <= 0.0) return 0.0;
    if (u >= 1.0) return 1.0;

    if (u > uK)
        return FA_Hermite(u, uK, 1.0, y0, 1.0, m0, 0.0);
    return FA_BaseCurve(u, gain);
}

float FA_EncodedShoulderMaxSlope(float gain, float uK)
{
    float y0, m0;
    FA_ShoulderTangents(gain, uK, y0, m0);

    float firstCode = clamp(FA_InputEncode1(uK), 1.0 / 255.0, 0.999);
    float previousCode = firstCode;
    float previousOutput = FA_OutputEncode1(
        FA_Hermite(FA_InputDecode1(firstCode), uK, 1.0, y0, 1.0, m0, 0.0));
    float maximumSlope = 0.0;

    for (int i = 1; i <= _FA_SHOULDER_SLOPE_SAMPLES; ++i)
    {
        float inputCode = lerp(firstCode, 1.0, (float)i / (float)_FA_SHOULDER_SLOPE_SAMPLES);
        float inputLinear = FA_InputDecode1(inputCode);
        float outputLinear = FA_Hermite(inputLinear, uK, 1.0, y0, 1.0, m0, 0.0);
        float outputCode = FA_OutputEncode1(outputLinear);
        float slope = (outputCode - previousOutput) / max(inputCode - previousCode, _FA_EPS_RATIO);
        maximumSlope = max(maximumSlope, slope);
        previousCode = inputCode;
        previousOutput = outputCode;
    }
    return maximumSlope;
}

float FA_ChooseKneeJoin(float gain, float knee)
{
    float requestedJoin = min(knee / max(gain, _FA_EPS_LUMA), 0.85);
    float desiredJoin = FA_ResolveKneeJoin(requestedJoin, gain);
    if (FA_EncodedShoulderMaxSlope(gain, desiredJoin) <= _FA_SHOULDER_MAX_CODE_SLOPE)
        return desiredJoin;

    float low = FA_ResolveKneeJoin(min(desiredJoin, _FA_SHOULDER_MIN_JOIN), gain);
    if (low > desiredJoin)
        low = desiredJoin;
    if (FA_EncodedShoulderMaxSlope(gain, low) > _FA_SHOULDER_MAX_CODE_SLOPE)
        return low;

    float high = desiredJoin;
    for (int i = 0; i < _FA_SHOULDER_JOIN_SEARCH_STEPS; ++i)
    {
        float mid = 0.5 * (low + high);
        float candidate = FA_ResolveKneeJoin(mid, gain);
        if (FA_EncodedShoulderMaxSlope(gain, candidate) <= _FA_SHOULDER_MAX_CODE_SLOPE)
            low = candidate;
        else
            high = mid;
    }
    return low;
}

void FA_LutSpan(float x, out int i0, out int i1, out float t)
{
    float fi = clamp(x, 0.0, (float)(_FA_LUT_SIZE - 1));
    i0 = (int)fi;
    i1 = min(i0 + 1, _FA_LUT_SIZE - 1);
    t = fi - (float)i0;
}

float FA_LutSampleShared(float x)
{
    int i0, i1; float t;
    FA_LutSpan(x, i0, i1, t);
    return lerp(FA_LutSh[i0], FA_LutSh[i1], t);
}

float FA_LutSampleNat(float x)
{
    int i0, i1; float t;
    FA_LutSpan(x, i0, i1, t);
    return lerp(FA_LutNat[i0], FA_LutNat[i1], t);
}

float FA_LUTFetch(float x)
{
    int i0, i1; float t;
    FA_LutSpan(x, i0, i1, t);
    float v0 = tex2Dfetch(FA_LUTSampler, int2(i0, 0)).r;
    float v1 = tex2Dfetch(FA_LUTSampler, int2(i1, 0)).r;
    return lerp(v0, v1, t);
}

void FA_FillLutSh(uint lane, float gain, float uK, float y0, float m0)
{
    for (uint i = lane; i < _FA_LUT_SIZE; i += 256)
    {
        float u = _FA_LUT_DOMAIN * (float)i / (float)(_FA_LUT_SIZE - 1);
        FA_LutSh[i] = FA_ComposedCurveEx(u, gain, uK, y0, m0);
    }
}

float FA_SignedCbrt(float c)
{
    return sign(c) * pow(abs(c), 1.0 / 3.0);
}

float3 FA_OklabFromLinear(float3 rgb)
{
    float3 lms;
    lms.x = dot(float3(0.4122214708, 0.5363325363, 0.0514459929), rgb);
    lms.y = dot(float3(0.2119034982, 0.6806995451, 0.1073969566), rgb);
    lms.z = dot(float3(0.0883024619, 0.2817188376, 0.6299787005), rgb);
    float3 lmsP = float3(FA_SignedCbrt(lms.x), FA_SignedCbrt(lms.y), FA_SignedCbrt(lms.z));
    return float3(
        dot(float3(0.2104542553, 0.7936177850, -0.0040720468), lmsP),
        dot(float3(1.9779984951, -2.4285922050, 0.4505937099), lmsP),
        dot(float3(0.0259040371, 0.7827717662, -0.8086757660), lmsP));
}

float3 FA_LinearFromOklab(float3 lab)
{
    float L = lab.x, a = lab.y, b = lab.z;
    float lp = L + 0.3963377774 * a + 0.2158037573 * b;
    float mp = L - 0.1055613458 * a - 0.0638541728 * b;
    float sp = L - 0.0894841775 * a - 1.2914855480 * b;
    float l = lp * lp * lp;
    float m = mp * mp * mp;
    float s = sp * sp * sp;
    return float3(
         4.0767416621 * l - 3.3077115913 * m + 0.2309699292 * s,
        -1.2684380046 * l + 2.6097574011 * m - 0.3413193965 * s,
        -0.0041960863 * l - 0.7034186147 * m + 1.7076147010 * s);
}

float3 FA_Inset(float3 rgb)
{
    return float3(
        dot(float3(0.842479062253094, 0.0423282422610123, 0.0423756549057051), rgb),
        dot(float3(0.0784335999999992, 0.878468636469772, 0.0784336), rgb),
        dot(float3(0.0792237451477643, 0.0791661274605434, 0.879142973793104), rgb));
}

float3 FA_Outset(float3 rgb)
{
    return float3(
        dot(float3(1.19687900512017, -0.0528968517574562, -0.0529716355144438), rgb),
        dot(float3(-0.0980208811401368, 1.15190312990417, -0.0980434501171241), rgb),
        dot(float3(-0.0990297440797205, -0.0989611768448433, 1.15107367264116), rgb));
}

float FA_WrapAngle(float a)
{
    return a - _FA_TWO_PI * floor((a + _FA_PI) / _FA_TWO_PI);
}

float FA_CompressiveRolloff(float x, float start)
{
    if (x <= start) return x;

    float endValue = 0.5 * (1.0 + start);
    if (x < 1.0)
    {
        float t = (x - start) / (1.0 - start);
        return start + (1.0 - start) * (t - 0.5 * t * t);
    }

    float over = x - 1.0;
    return 1.0 - (1.0 - endValue) / (1.0 + 4.0 * over * over);
}

float3 FA_GamutRowsAt(float u, float kl, float km, float ks)
{
    float l_ = 1.0 + u * kl;
    float m_ = 1.0 + u * km;
    float s_ = 1.0 + u * ks;
    float l = l_ * l_ * l_;
    float m = m_ * m_ * m_;
    float s = s_ * s_ * s_;
    return float3(
         4.0767416621 * l - 3.3077115913 * m + 0.2309699292 * s,
        -1.2684380046 * l + 2.6097574011 * m - 0.3413193965 * s,
        -0.0041960863 * l - 0.7034186147 * m + 1.7076147010 * s);
}

float FA_MinGamutRow(float u, float kl, float km, float ks)
{
    float3 rows = FA_GamutRowsAt(u, kl, km, ks);
    return min(rows.x, min(rows.y, rows.z));
}

float FA_RowDipCandidate(float A, float B, float C, float D, float uEnd, float best)
{
    float fe = ((A * uEnd + B) * uEnd + C) * uEnd + D;
    if (fe < -1.0e-6 && uEnd < best) best = uEnd;

    float disc = B * B - 3.0 * A * C;
    if (abs(A) > 1.0e-9)
    {
        if (disc > 0.0)
        {
            float sq = sqrt(disc);
            float u1 = (-B - sq) / (3.0 * A);
            float u2 = (-B + sq) / (3.0 * A);
            float f1 = ((A * u1 + B) * u1 + C) * u1 + D;
            if (u1 > 0.0 && u1 < uEnd && f1 < -1.0e-6 && u1 < best) best = u1;
            float f2 = ((A * u2 + B) * u2 + C) * u2 + D;
            if (u2 > 0.0 && u2 < uEnd && f2 < -1.0e-6 && u2 < best) best = u2;
        }
    }
    else if (abs(B) > 1.0e-9)
    {
        float u = -C / (2.0 * B);
        float f = ((A * u + B) * u + C) * u + D;
        if (u > 0.0 && u < uEnd && f < -1.0e-6 && u < best) best = u;
    }
    return best;
}

float FA_FirstDipLocation(float uEnd, float kl, float km, float ks)
{
    float kl2 = kl * kl, km2 = km * km, ks2 = ks * ks;
    float kl3 = kl2 * kl, km3 = km2 * km, ks3 = ks2 * ks;

    float dip = FA_RowDipCandidate(
        +4.0767416621 * kl3 - 3.3077115913 * km3 + 0.2309699292 * ks3,
        3.0 * (+4.0767416621 * kl2 - 3.3077115913 * km2 + 0.2309699292 * ks2),
        3.0 * (+4.0767416621 * kl  - 3.3077115913 * km  + 0.2309699292 * ks),
        +4.0767416621 - 3.3077115913 + 0.2309699292, uEnd, 1.0e30);
    dip = FA_RowDipCandidate(
        -1.2684380046 * kl3 + 2.6097574011 * km3 - 0.3413193965 * ks3,
        3.0 * (-1.2684380046 * kl2 + 2.6097574011 * km2 - 0.3413193965 * ks2),
        3.0 * (-1.2684380046 * kl  + 2.6097574011 * km  - 0.3413193965 * ks),
        -1.2684380046 + 2.6097574011 - 0.3413193965, uEnd, dip);
    dip = FA_RowDipCandidate(
        -0.0041960863 * kl3 - 0.7034186147 * km3 + 1.7076147010 * ks3,
        3.0 * (-0.0041960863 * kl2 - 0.7034186147 * km2 + 1.7076147010 * ks2),
        3.0 * (-0.0041960863 * kl  - 0.7034186147 * km  + 1.7076147010 * ks),
        -0.0041960863 - 0.7034186147 + 1.7076147010, uEnd, dip);
    return (dip < 1.0e29) ? dip : 0.0;
}

float FA_BisectFirstCrossing(float uDip, float kl, float km, float ks)
{
    float lo = 0.0;
    float hi = uDip;
    [loop]
    for (int repair = 0; repair < 30; ++repair)
    {
        float mid = 0.5 * (lo + hi);
        if (FA_MinGamutRow(mid, kl, km, ks) >= 0.0) lo = mid;
        else hi = mid;
    }
    return lo;
}

float FA_FitHalley(float a, float b, float k0, float k1, float k2, float k3, float k4,
                   float wl, float wm, float ws, float kl, float km, float ks)
{
    float S = k0 + k1 * a + k2 * b + k3 * a * a + k4 * a * b;
    [unroll]
    for (int refine = 0; refine < 2; ++refine)
    {
        float l_ = 1.0 + S * kl;
        float m_ = 1.0 + S * km;
        float s_ = 1.0 + S * ks;
        float l = l_ * l_ * l_;
        float m = m_ * m_ * m_;
        float s = s_ * s_ * s_;
        float ldS = 3.0 * kl * l_ * l_;
        float mdS = 3.0 * km * m_ * m_;
        float sdS = 3.0 * ks * s_ * s_;
        float ldS2 = 6.0 * kl * kl * l_;
        float mdS2 = 6.0 * km * km * m_;
        float sdS2 = 6.0 * ks * ks * s_;
        float F  = wl * l + wm * m + ws * s;
        float F1 = wl * ldS + wm * mdS + ws * sdS;
        float F2 = wl * ldS2 + wm * mdS2 + ws * sdS2;
        S -= F * F1 / (F1 * F1 - 0.5 * F * F2);
    }
    return S;
}

bool FA_TryRegion(float a, float b, float kl, float km, float ks,
                  float k0, float k1, float k2, float k3, float k4,
                  float wl, float wm, float ws, int rowIdx, out float S)
{
    S = FA_FitHalley(a, b, k0, k1, k2, k3, k4, wl, wm, ws, kl, km, ks);
    if (!FA_Finite1(S) || S <= 0.0 || S >= 4.0) return false;

    float uDip = FA_FirstDipLocation(S * (1.0 - 1.0e-4), kl, km, ks);
    if (uDip > 0.0)
    {
        S = FA_BisectFirstCrossing(uDip, kl, km, ks);
        return true;
    }

    float3 rows = FA_GamutRowsAt(S, kl, km, ks);
    float F = (rowIdx == 0) ? rows.x : ((rowIdx == 1) ? rows.y : rows.z);
    return abs(F) <= 1.0e-5;
}

float FA_ComputeMaxSaturation(float a, float b)
{
    float kl = +0.3963377774 * a + 0.2158037573 * b;
    float km = -0.1055613458 * a - 0.0638541728 * b;
    float ks = -0.0894841775 * a - 1.2914855480 * b;

    float S;
    bool ok;
    if (-1.88170328 * a - 0.80936493 * b > 1.0)
        ok = FA_TryRegion(a, b, kl, km, ks, +1.19086277, +1.76576728, +0.59662641, +0.75515197, +0.56771245,
                          +4.0767416621, -3.3077115913, +0.2309699292, 0, S);
    else if (1.81444104 * a - 1.19445276 * b > 1.0)
        ok = FA_TryRegion(a, b, kl, km, ks, +0.73956515, -0.45954404, +0.08285427, +0.12541070, +0.14503204,
                          -1.2684380046, +2.6097574011, -0.3413193965, 1, S);
    else
        ok = FA_TryRegion(a, b, kl, km, ks, +1.35733652, -0.00915799, -1.15130210, -0.50559606, +0.00692167,
                          -0.0041960863, -0.7034186147, +1.7076147010, 2, S);

    if (ok) return S;

    float Sa, Sb;
    bool okA = FA_TryRegion(a, b, kl, km, ks, +0.73956515, -0.45954404, +0.08285427, +0.12541070, +0.14503204,
                            -1.2684380046, +2.6097574011, -0.3413193965, 1, Sa);
    bool okB = FA_TryRegion(a, b, kl, km, ks, +1.35733652, -0.00915799, -1.15130210, -0.50559606, +0.00692167,
                            -0.0041960863, -0.7034186147, +1.7076147010, 2, Sb);
    if (okA && okB) return min(Sa, Sb);
    if (okA) return Sa;
    if (okB) return Sb;

    return FA_BisectFirstCrossing(0.85, kl, km, ks);
}

float FA_GamutMaxChroma(float L, float a, float b)
{
    float S = FA_ComputeMaxSaturation(a, b);
    S = clamp(S, 0.0, 4.0);

    float kl = +0.3963377774 * a + 0.2158037573 * b;
    float km = -0.1055613458 * a - 0.0638541728 * b;
    float ks = -0.0894841775 * a - 1.2914855480 * b;

    float3 rgbAtMax = FA_LinearFromOklab(float3(1.0, S * a, S * b));
    float LCusp = pow(max(max(rgbAtMax.r, max(rgbAtMax.g, rgbAtMax.b)), 1.0e-6), -1.0 / 3.0);

    float t;
    if (L <= LCusp)
    {
        t = S * L;
    }
    else
    {
        t = S * LCusp * (L - 1.0) / (LCusp - 1.0);

        float lDt = kl;
        float mDt = km;
        float sDt = ks;

        [unroll]
        for (int refine = 0; refine < 3; ++refine)
        {
            float l_ = L + t * kl;
            float m_ = L + t * km;
            float s_ = L + t * ks;
            float l = l_ * l_ * l_;
            float m = m_ * m_ * m_;
            float s = s_ * s_ * s_;
            float ldt = 3.0 * lDt * l_ * l_;
            float mdt = 3.0 * mDt * m_ * m_;
            float sdt = 3.0 * sDt * s_ * s_;
            float ldt2 = 6.0 * lDt * lDt * l_;
            float mdt2 = 6.0 * mDt * mDt * m_;
            float sdt2 = 6.0 * sDt * sDt * s_;

            float rD = 4.0767416621 * l - 3.3077115913 * m + 0.2309699292 * s - 1.0;
            float r1 = 4.0767416621 * ldt - 3.3077115913 * mdt + 0.2309699292 * sdt;
            float r2 = 4.0767416621 * ldt2 - 3.3077115913 * mdt2 + 0.2309699292 * sdt2;

            float gD = -1.2684380046 * l + 2.6097574011 * m - 0.3413193965 * s - 1.0;
            float g1 = -1.2684380046 * ldt + 2.6097574011 * mdt - 0.3413193965 * sdt;
            float g2 = -1.2684380046 * ldt2 + 2.6097574011 * mdt2 - 0.3413193965 * sdt2;

            float bD = -0.0041960863 * l - 0.7034186147 * m + 1.7076147010 * s - 1.0;
            float b1 = -0.0041960863 * ldt - 0.7034186147 * mdt + 1.7076147010 * sdt;
            float b2 = -0.0041960863 * ldt2 - 0.7034186147 * mdt2 + 1.7076147010 * sdt2;

            float F = rD, F1 = r1, F2 = r2;
            if (gD > F) { F = gD; F1 = g1; F2 = g2; }
            if (bD > F) { F = bD; F1 = b1; F2 = b2; }

            float denom = F1 * F1 - 0.5 * F * F2;
            t -= (abs(denom) > 1.0e-9) ? (F * F1 / denom)
                                       : ((abs(F1) > 1.0e-9) ? (F / F1) : 0.0);
            t = clamp(t, 0.0, S * L);
        }

        t = clamp(t, 0.0, S * L);
    }

    if (!FA_Finite1(t) || t < 0.0) t = 0.0;
    return t;
}

float FA_IGN(float x, float y)
{
    return frac(52.9829189 * frac(0.06711056 * x + 0.00583715 * y));
}

static const float3x3 FA_RGB_TO_LMS = float3x3(
    0.4122214708, 0.5363325363, 0.0514459929,
    0.2119034982, 0.6806995451, 0.1073969566,
    0.0883024619, 0.2817188376, 0.6299787005);

static const float3x3 FA_LMS_TO_RGB = float3x3(
     4.0767416621, -3.3077115913,  0.2309699292,
    -1.2684380046,  2.6097574011, -0.3413193965,
    -0.0041960863, -0.7034186147,  1.7076147010);

static const float3 FA_WB_REFERENCE_LMS = float3(1.0106792805, 1.0017568775, 1.0211812566);

float3 FA_TempWhiteRGB(float tempK)
{
    float u = 1000.0 / tempK;
    float u2 = u * u;
    float u3 = u2 * u;
    float x = (tempK < 4000.0)
        ? -0.2661239 * u3 - 0.2343580 * u2 + 0.8776956 * u + 0.179910
        : -3.0258469 * u3 + 2.1070379 * u2 + 0.2226347 * u + 0.240390;
    float x2 = x * x;
    float x3 = x2 * x;
    float y;
    if (tempK < 2222.0)
        y = -1.1063814 * x3 - 1.34811020 * x2 + 2.18555832 * x - 0.20219683;
    else if (tempK < 4000.0)
        y = -0.9549476 * x3 - 1.37418593 * x2 + 2.09137015 * x - 0.16748867;
    else
        y = 3.0817580 * x3 - 5.87338670 * x2 + 3.75112997 * x - 0.37001483;
    float invY = 1.0 / max(y, 1.0e-4);
    float X = x * invY;
    float Z = (1.0 - x - y) * invY;

    float3 w = float3(
        3.2406255 * X - 1.5372080 - 0.4986286 * Z,
       -0.9689307 * X + 1.8757561 + 0.0415175 * Z,
        0.0557101 * X - 0.2040211 + 1.0569959 * Z);
    w = max(w, 0.0);
    return w / max(dot(w, FA_LUMA), 1.0e-6);
}

float3 FA_ColorTempGain()
{
    float3 white = FA_TempWhiteRGB(clamp(ColorTemp, 1667.0, 25000.0));

    float3 lab = FA_OklabFromLinear(white);
    float C = sqrt(lab.y * lab.y + lab.z * lab.z);
    if (C > _FA_WB_CHROMA_MAX)
    {
        float c2 = _FA_WB_CHROMA_MAX + (C - _FA_WB_CHROMA_MAX) * _FA_WB_CHROMA_EXCESS;
        lab.y *= c2 / C;
        lab.z *= c2 / C;
        white = FA_LinearFromOklab(lab);
        white = max(white, 0.0);
        white /= max(dot(white, FA_LUMA), 1.0e-4);
    }

    float3 lmsW = mul(FA_RGB_TO_LMS, white);
    return lmsW / FA_WB_REFERENCE_LMS;
}

float3 FA_WhiteBalance(float3 rgb, float3 wbGain)
{
    float3 lms = mul(FA_RGB_TO_LMS, rgb) * wbGain;
    return mul(FA_LMS_TO_RGB, lms);
}

float3 FA_AwbNormLuma(float3 e)
{
    return e / max(dot(e, FA_LUMA), 1.0e-6);
}

float FA_AwbPlausibility(float3 e)
{
    float agg = saturate(AWBAggressiveness);
    float X = dot(e, float3(0.4124564, 0.3575761, 0.1804375));
    float Y = max(dot(e, FA_LUMA), 1.0e-6);
    float Z = dot(e, float3(0.0193339, 0.1191920, 0.9503041));
    float sum = max(X + Y + Z, 1.0e-6);
    float x = X / sum;
    float y = Y / sum;
    float denom = 0.1858 - y;
    denom = (abs(denom) < 1.0e-4) ? ((denom < 0.0) ? -1.0e-4 : 1.0e-4) : denom;
    float n = (x - 0.3320) / denom;
    float cct = 449.0 * n * n * n + 3525.0 * n * n + 6823.3 * n + 5520.33;
    float cctFloor = lerp(0.35, 0.75, agg);
    float cctPlaus = (cct > 1667.0 && cct < 25000.0)
                   ? (cctFloor + (1.0 - cctFloor) * smoothstep(2000.0, 3400.0, cct)
                            * (1.0 - smoothstep(14000.0, 26000.0, cct)))
                   : 0.0;
    float duvPlaus = 0.0;
    if (cct > 1667.0 && cct < 25000.0)
    {
        float lu = 1000.0 / cct;
        float lu2 = lu * lu;
        float lu3 = lu2 * lu;
        float lx = (cct < 4000.0)
            ? -0.2661239 * lu3 - 0.2343580 * lu2 + 0.8776956 * lu + 0.179910
            : -3.0258469 * lu3 + 2.1070379 * lu2 + 0.2226347 * lu + 0.240390;
        float ly;
        if (cct < 2222.0)
            ly = -1.1063814 * lx * lx * lx - 1.34811020 * lx * lx + 2.18555832 * lx - 0.20219683;
        else if (cct < 4000.0)
            ly = -0.9549476 * lx * lx * lx - 1.37418593 * lx * lx + 2.09137015 * lx - 0.16748867;
        else
            ly = 3.0817580 * lx * lx * lx - 5.87338670 * lx * lx + 3.75112997 * lx - 0.37001483;
        float duv = length(float2(x - lx, y - ly));
        float duvLo = lerp(0.008, 0.026, agg);
        float duvHi = lerp(0.03, 0.08, agg);
        duvPlaus = 1.0 - smoothstep(duvLo, duvHi, duv);
    }
    float3 logE = log(max(e, 1.0e-6));
    float chroma = length(logE - dot(logE, FA_LUMA));
    float chromaPenalty = 0.75 - 0.45 * agg;
    float chromaLo = lerp(_FA_AWB_PLAUS_CHROMA_LO, 0.95, agg);
    float chromaHi = lerp(_FA_AWB_PLAUS_CHROMA_HI, 1.90, agg);
    float chromaPlaus = 1.0 - chromaPenalty * smoothstep(chromaLo, chromaHi, chroma);
    return saturate(cctPlaus * chromaPlaus * duvPlaus);
}

float3 FA_AwbCorrectionLog(float3 e, float3 refWhite)
{
    float3 corr = refWhite / max(e, 1.0e-4);
    corr /= max(dot(corr, FA_LUMA), 1.0e-6);
    float3 l = log(max(corr, 1.0e-6));
    l -= dot(l, FA_LUMA);
    return l;
}

void FA_LutPath(float3 rgbIn, out float3 u, out float3 linearOut, out float3 codeOut)
{
    float3 w = FA_Inset(float3(1.0, 1.0, 1.0));
    float lutScale = (float)(_FA_LUT_SIZE - 1) / _FA_LUT_DOMAIN;

    u = clamp(FA_Inset(FA_Decode(rgbIn)) / w, 0.0, _FA_LUT_DOMAIN);
    float3 outv = float3(FA_LutSampleShared(u.r * lutScale),
                         FA_LutSampleShared(u.g * lutScale),
                         FA_LutSampleShared(u.b * lutScale));
    linearOut = clamp(max(FA_Outset(outv * w), 0.0), 0.0, 1.0);
    codeOut = 255.0 * FA_Encode(linearOut);
}

bool FA_ValidateLut()
{
    int passed = 1;
    float lutScale = (float)(_FA_LUT_SIZE - 1) / _FA_LUT_DOMAIN;
    float inputStep = 255.0 / (float)(_FA_VALIDATION_CODES - 1);

    float3 previousCode = float3(-1.0, -1.0, -1.0);
    float3 previousCodeFloat = float3(-1.0, -1.0, -1.0);
    float previousNativeCode = 0.0;
    [loop]
    for (int i = 0; i < _FA_VALIDATION_CODES; ++i)
    {
        float c = (float)i / (float)(_FA_VALIDATION_CODES - 1);
        float3 u, linearOut, codeOutFloat;
        FA_LutPath(c.xxx, u, linearOut, codeOutFloat);
        float3 codeOut = round(codeOutFloat);
        float nativeCode = 255.0 * FA_OutputEncode1(
            FA_LutSampleNat(FA_InputDecode1(c) * lutScale));
        if (i > 0)
        {
            if (any(codeOut < previousCode)) passed = 0;
            float3 outSlope = (codeOutFloat - previousCodeFloat) / inputStep;
            if (u.x > FA_StateJoin &&
                any(outSlope > _FA_SHOULDER_MAX_CODE_SLOPE + 0.05))
                passed = 0;
            float nativeSlope = (nativeCode - previousNativeCode) / inputStep;
            float stepLimit = max(_FA_SHOULDER_MAX_CODE_SLOPE + 0.05,
                                  _FA_FULLRAMP_GUARD_MULT * nativeSlope);
            if (nativeSlope < _FA_FULLRAMP_MIN_REF ||
                nativeCode < _FA_FULLRAMP_MIN_REF_CODE)
            {
                float cPrev = (float)(i - 1) / (float)(_FA_VALIDATION_CODES - 1);
                float passSlope = 255.0 *
                    (FA_OutputEncode1(FA_InputDecode1(c))
                   - FA_OutputEncode1(FA_InputDecode1(cPrev))) / inputStep;
                stepLimit = max(stepLimit, passSlope);
            }
            if (outSlope.x > stepLimit)
                passed = 0;
        }
        previousCode = codeOut;
        previousCodeFloat = codeOutFloat;
        previousNativeCode = nativeCode;
    }

    for (int greyIndex = 0; greyIndex < 4 && passed != 0; ++greyIndex)
    {
        float grey = 0.25 * (float)greyIndex;
        for (int hueIndex = 0; hueIndex < 6 && passed != 0; ++hueIndex)
        {
            float3 hueMask = float3(1.0, 0.0, 0.0);
            if (hueIndex == 1) hueMask = float3(0.0, 1.0, 0.0);
            else if (hueIndex == 2) hueMask = float3(0.0, 0.0, 1.0);
            else if (hueIndex == 3) hueMask = float3(0.0, 1.0, 1.0);
            else if (hueIndex == 4) hueMask = float3(1.0, 0.0, 1.0);
            else if (hueIndex == 5) hueMask = float3(1.0, 1.0, 0.0);

            float3 previousChromaCode = float3(-1.0, -1.0, -1.0);
            float previousChromaLuma = -1.0;
            const int chromaSteps = 16;
            float chromaInputCodes = max((1.0 - grey) * 255.0 / (float)chromaSteps, _FA_EPS_RATIO);
            [loop]
            for (int s = 0; s <= chromaSteps; ++s)
            {
                float t = (float)s / (float)chromaSteps;
                float3 chromaRampIn = clamp(grey.xxx + hueMask * (t * (1.0 - grey)), 0.0, 1.0);
                float3 chromaU, chromaLinear, chromaCodeOut;
                FA_LutPath(chromaRampIn, chromaU, chromaLinear, chromaCodeOut);
                float chromaLuma = 255.0 * dot(chromaLinear, FA_LUMA);
                if (s > 0)
                {
                    if (any(previousChromaCode - chromaCodeOut > 3.0 * chromaInputCodes))
                        passed = 0;
                    if (max(chromaU.x, max(chromaU.y, chromaU.z)) <= FA_StateJoin &&
                        previousChromaLuma - chromaLuma > 0.0025 * chromaInputCodes)
                        passed = 0;
                }
                previousChromaCode = chromaCodeOut;
                previousChromaLuma = chromaLuma;
            }
        }
    }

    if (!(FA_LutSh[0] >= 0.0 && FA_LutSh[0] <= 1.000001)) passed = 0;
    [loop]
    for (int i = 1; i < _FA_LUT_SIZE; ++i)
    {
        if (!(FA_LutSh[i] >= FA_LutSh[i - 1] - _FA_EPS_RATIO) ||
            !(FA_LutSh[i] >= 0.0) || !(FA_LutSh[i] <= 1.000001))
        {
            passed = 0;
            break;
        }
    }

    return passed != 0;
}

[numthreads(256, 1, 1)]
void FA_StateCS(uint3 id : SV_DispatchThreadID, uint3 tid : SV_GroupThreadID)
{
    uint lane = tid.x;

    if (OverallStrength <= 0.0)
    {
        if (lane < _FA_HIST_BINS)
        {
            tex2Dstore(FA_HistStorage, int2((int)lane, 0), 0u);
            tex2Dstore(FA_HistPrevStorage, int2((int)lane, 0), float4(0.0, 0.0, 0.0, 0.0));
            tex2Dstore(FA_HistPrevStorage, int2((int)lane, 1), float4(0.0, 0.0, 0.0, 0.0));
        }
        if (lane < 3)
            tex2Dstore(FA_HistStorage, int2(_FA_HIST_BINS + (int)lane, 0), 0u);
        if (lane < 2)
            tex2Dstore(FA_StateStorage, int2((int)lane, 0), float4(0.0, 0.0, 0.0, 0.0));
        if (lane == 2)
            tex2Dstore(FA_StateStorage, int2(2, 0), float4(0.0, -1.0, -1.0, -1.0));
        return;
    }

    if (lane < _FA_HIST_BINS)
    {
        FA_HistSh[lane] = tex2Dfetch(FA_HistStorage, int2((int)lane, 0)).x;
        FA_SmSh[lane] = tex2Dfetch(FA_HistPrevStorage, int2((int)lane, 0)).r;
        FA_RefSh[lane] = tex2Dfetch(FA_HistPrevStorage, int2((int)lane, 1)).r;
        if (!FA_Finite1(FA_SmSh[lane]) || FA_SmSh[lane] < 0.0) FA_SmSh[lane] = 0.0;
        if (!FA_Finite1(FA_RefSh[lane]) || FA_RefSh[lane] < 0.0) FA_RefSh[lane] = 0.0;
    }
    uint histBright = 0u;
    uint histSamples = 0u;
    if (lane == 0)
    {
        FA_T = tex2Dfetch(FA_HistStorage, int2(_FA_HIST_BINS, 0)).x;
        histBright = tex2Dfetch(FA_HistStorage, int2(_FA_HIST_BINS + 1, 0)).x;
        histSamples = tex2Dfetch(FA_HistStorage, int2(_FA_HIST_BINS + 2, 0)).x;
    }
    barrier();

    if (lane < _FA_HIST_BINS)
        tex2Dstore(FA_HistStorage, int2((int)lane, 0), 0u);
    if (lane < 3)
        tex2Dstore(FA_HistStorage, int2(_FA_HIST_BINS + (int)lane, 0), 0u);

    float totalRaw = frametime / 1000.0;
    bool stalled = totalRaw > 0.5;
    float total = clamp(totalRaw, 0.001, 0.5);
    bool haveFrame = (FA_T >= (uint)_FA_AE_MIN_T) && !stalled;
    float invT = 1.0 / (float)FA_T;
    float histBlend = 1.0 - exp(-total / _FA_AE_TAU_HIST);

    if (lane < _FA_HIST_BINS && haveFrame)
    {
        float fresh = (float)FA_HistSh[lane] * invT;
        FA_SmSh[lane] = lerp(FA_SmSh[lane], fresh, histBlend);
    }
    barrier();

    if (lane == 0)
    {
        FA_StateFail = 0;
        FA_UpdateHistRef = 0;

        float histSum = 0.0;
        [loop]
        for (int i = 0; i < _FA_HIST_BINS; ++i)
            histSum += FA_SmSh[i];
        if (!FA_Finite1(histSum) || histSum < 0.0) histSum = 0.0;

        float pMid = _FA_LOG_MAX;
        float pHigh = _FA_LOG_MAX;
        float pTop = _FA_LOG_MAX;
        if (histSum > 1.0e-4)
        {
            const float binWidth = _FA_LOG_RANGE / (float)_FA_HIST_BINS;
            const float norm = 1.0 / histSum;
            float cumulative = 0.0;
            bool fMid = false, fHigh = false, fTop = false;
            [loop]
            for (int i = 0; i < _FA_HIST_BINS; ++i)
            {
                float h = FA_SmSh[i] * norm;
                if (h <= 0.0) continue;
                float previous = cumulative;
                cumulative += h;
                if (!fMid && cumulative >= _FA_AE_P_MID)
                {
                    pMid = _FA_LOG_MIN + ((float)i + saturate((_FA_AE_P_MID - previous) / max(h, 1.0e-8))) * binWidth;
                    fMid = true;
                }
                if (!fHigh && cumulative >= _FA_AE_P_HIGH)
                {
                    pHigh = _FA_LOG_MIN + ((float)i + saturate((_FA_AE_P_HIGH - previous) / max(h, 1.0e-8))) * binWidth;
                    fHigh = true;
                }
                if (!fTop && cumulative >= _FA_AE_P_TOP)
                {
                    pTop = _FA_LOG_MIN + ((float)i + saturate((_FA_AE_P_TOP - previous) / max(h, 1.0e-8))) * binWidth;
                    fTop = true;
                }
            }
            if (!fMid) { pMid = _FA_LOG_MAX; pHigh = _FA_LOG_MAX; }
            else if (!fHigh) { pHigh = pMid; }
            if (!fTop) pTop = _FA_LOG_MAX;
        }

        float refDist = 0.0;
        if (FA_T > 0u)
        {
            [loop]
            for (int i = 0; i < _FA_HIST_BINS; ++i)
            {
                float fresh = (float)FA_HistSh[i] * invT;
                refDist += abs(fresh - FA_RefSh[i]);
            }
        }
        float D = 0.5 * refDist;
        if (!FA_Finite1(D)) D = 0.0;

        float4 old0 = tex2Dfetch(FA_StateStorage, int2(0, 0));
        float4 old1 = tex2Dfetch(FA_StateStorage, int2(1, 0));
        if (!FA_Finite1(old0.x) || !FA_Finite1(old0.y) || !FA_Finite1(old0.z) || !FA_Finite1(old0.w) ||
            !FA_Finite1(old1.x) || !FA_Finite1(old1.y) || !FA_Finite1(old1.z) || !FA_Finite1(old1.w))
        {
            old0 = float4(0.0, 0.50, 0.0, 0.0);
            old1 = float4(0.0, 0.0, 0.0, _FA_LOG_MAX);
        }
        float x = old0.x;
        float knee = clamp(old0.y, _FA_KNEE_MIN, _FA_KNEE_MAX);
        float cutTimer = old0.z;
        float cutBoost = old0.w;
        bool initialised = old1.x > 0.5;

        bool cutEvent = false;
        if (haveFrame)
        {
            cutTimer = (D > _FA_AE_CUT_DIST) ? cutTimer + total : 0.0;
            if (cutTimer >= _FA_AE_CUT_CONFIRM)
            {
                cutEvent = true;
                cutTimer = 0.0;
                cutBoost = 1.0;
                FA_UpdateHistRef = 1;
            }
            else
            {
                cutBoost *= exp(-total / _FA_AE_CUT_BOOST_TAU);
                FA_UpdateHistRef = (D <= _FA_AE_CUT_DIST) ? 1 : 0;
            }
        }

        float pTopSm = clamp(old1.w, _FA_LOG_MIN, _FA_LOG_MAX);
        if (haveFrame && !initialised)
        {
            pTopSm = pTop;
        }
        else if (haveFrame)
        {
            float topTau = cutEvent ? _FA_AE_TOP_TAU_CUT : _FA_AE_TOP_TAU;
            pTopSm += (pTop - pTopSm) * (1.0 - exp(-total / topTau));
        }

        float brightFraction = (histSamples > 0u) ? saturate((float)histBright / (float)histSamples) : 0.0;
        float clipF = 1.0 - smoothstep(_FA_AE_CLIP_LO, _FA_AE_CLIP_HI, brightFraction);
        float eGrey = (OutputEncoding == 0) ? _FA_EGREY_SRGB : _FA_EGREY_GAMMA22;
        float darkGate = smoothstep(_FA_AE_DARK_GATE_LO, _FA_AE_DARK_GATE_HI, pMid);

        float keyBias = -_FA_AE_KEY_DARK_BIAS * (1.0 - smoothstep(_FA_AE_KEY_DARK_LO, _FA_AE_KEY_DARK_HI, pMid))
                      - _FA_AE_KEY_BRIGHT_BIAS * smoothstep(_FA_AE_KEY_BRIGHT_LO, _FA_AE_KEY_BRIGHT_HI, pMid);
        float targetEV = eGrey - pMid + keyBias;
        if (targetEV < 0.0) targetEV *= clipF;
        float predictedTop = pTopSm + targetEV;
        targetEV -= _FA_AE_TOP_PULL * max(predictedTop - (_FA_LOG_MAX - _FA_AE_TOP_HEADROOM), 0.0);
        if (targetEV > 0.0) targetEV *= darkGate;
        targetEV = clamp(targetEV, -_FA_AE_EV_LIMIT, _FA_AE_EV_LIMIT);
        if (!FA_Finite1(targetEV)) targetEV = 0.0;

        float eHi = pHigh + clamp(pTopSm - pHigh, 0.0, _FA_KNEE_TAIL_MAX_EV);
        float kneeRaw = lerp(_FA_KNEE_MIN, _FA_KNEE_MAX, saturate((eHi - _FA_KNEE_E90_LO) / (_FA_KNEE_E90_HI - _FA_KNEE_E90_LO)));

        if (haveFrame && !initialised)
        {
            x = targetEV;
            knee = kneeRaw;
            initialised = true;
        }
        else if (haveFrame)
        {
            if (cutEvent)
            {
                float snapCap = _FA_AE_RATE_CUT * total;
                x += clamp((targetEV - x) * _FA_AE_CUT_SNAP, -snapCap, snapCap);
            }

            float rateCap = lerp(_FA_AE_RATE, _FA_AE_RATE_CUT, saturate(cutBoost));
            int steps = (int)ceil(total / 0.0333);
            float dt = total / (float)steps;
            [loop]
            for (int st = 0; st < steps; ++st)
            {
                float err = targetEV - x;
                if (abs(err) > _FA_AE_DEADBAND)
                {
                    float tau = (targetEV < x) ? _FA_AE_TAU_BRIGHT : _FA_AE_TAU_DARK;
                    float xPrev = x;
                    x += err * (1.0 - exp(-dt / tau));
                    float maxStep = rateCap * dt;
                    x = clamp(x, xPrev - maxStep, xPrev + maxStep);
                }
            }
            if (AutoHighlightKnee)
                knee += (kneeRaw - knee) * (1.0 - exp(-total / _FA_AE_KNEE_TAU));
        }

        if (!FA_Finite1(x)) x = targetEV;

        tex2Dstore(FA_StateStorage, int2(0, 0), float4(x, knee, cutTimer, cutBoost));
        tex2Dstore(FA_StateStorage, int2(1, 0), float4(initialised ? 1.0 : 0.0, pMid, clipF, pTopSm));
        tex2Dstore(FA_StateStorage, int2(2, 0), float4(D, saturate(cutBoost), 0.0, 0.0));

        float gainEV = clamp(x, -_FA_AE_EV_LIMIT, _FA_AE_EV_LIMIT)
                     + clamp(BrightnessOffset, -_FA_GAIN_LIMIT, _FA_GAIN_LIMIT);
        gainEV = min(gainEV, _FA_LOG_MAX);

        float buildKnee = AutoHighlightKnee ? clamp(knee, _FA_KNEE_MIN, _FA_KNEE_MAX) : HighlightKnee;

        FA_StateGain = exp2(gainEV);
        FA_StateJoin = FA_ChooseKneeJoin(FA_StateGain, buildKnee);

        float3 wbBaseGain = FA_ColorTempGain();
        if (AutoWhiteBalance) wbBaseGain = float3(1.0, 1.0, 1.0);
        tex2Dstore(FA_WBStorage, int2(0, 0), float4(wbBaseGain, 0.0));
    }
    barrier();

    if (lane < _FA_HIST_BINS)
        tex2Dstore(FA_HistPrevStorage, int2((int)lane, 0), float4(FA_SmSh[lane], 0.0, 0.0, 0.0));
    if (lane < _FA_HIST_BINS && FA_UpdateHistRef != 0 && FA_T > 0u)
    {
        float fresh = (float)FA_HistSh[lane] * invT;
        tex2Dstore(FA_HistPrevStorage, int2((int)lane, 1), float4(fresh, 0.0, 0.0, 0.0));
    }

    for (uint i = lane; i < _FA_LUT_SIZE; i += 256)
    {
        float u = _FA_LUT_DOMAIN * (float)i / (float)(_FA_LUT_SIZE - 1);
        FA_LutNat[i] = FA_Dn(FA_StateGain * u);
    }
    barrier();

    for (int attempt = 0; attempt < 4; ++attempt)
    {
        float buildY0, buildM0;
        FA_ShoulderTangents(FA_StateGain, FA_StateJoin, buildY0, buildM0);
        FA_FillLutSh(lane, FA_StateGain, FA_StateJoin, buildY0, buildM0);
        barrier();

        if (lane == 0)
        {
            FA_StateFail = FA_ValidateLut() ? 0 : 1;
            if (FA_StateFail != 0 && attempt < 3)
                FA_StateJoin = FA_ResolveKneeJoin(
                    max(_FA_U_B * 1.25, FA_StateJoin - 0.025), FA_StateGain);
        }
        barrier();
        if (FA_StateFail == 0) break;
    }

    for (int tier = 0; tier < 4 && FA_StateFail != 0; ++tier)
    {
        if (lane == 0)
            FA_StateJoin = 0.85 - 0.20 * (float)tier;
        barrier();
        float flatY0 = FA_BaseCurve(FA_StateJoin, FA_StateGain);
        FA_FillLutSh(lane, FA_StateGain, FA_StateJoin, flatY0, 0.0);
        barrier();
        if (lane == 0)
            FA_StateFail = FA_ValidateLut() ? 0 : 1;
        barrier();
    }

    if (FA_StateFail != 0)
    {
        if (lane == 0)
            FA_StateJoin = 1.0;
        barrier();
        for (uint i = lane; i < _FA_LUT_SIZE; i += 256)
            FA_LutSh[i] = saturate(FA_LutNat[i]);
        barrier();
        if (lane == 0)
            FA_StateFail = FA_ValidateLut() ? 0 : 1;
        barrier();
    }

    if (FA_StateFail != 0)
    {
        if (lane == 0)
            FA_StateJoin = 1.0;
        barrier();
        for (uint i = lane; i < _FA_LUT_SIZE; i += 256)
            FA_LutSh[i] = (float)i / (float)(_FA_LUT_SIZE - 1);
        barrier();
        if (lane == 0)
            FA_StateFail = FA_ValidateLut() ? 0 : 1;
        barrier();
    }

    for (uint i = lane; i < _FA_LUT_SIZE; i += 256)
        tex2Dstore(FA_LUTStorage, int2((int)i, 0), float4(FA_LutSh[i], 0.0, 0.0, 0.0));
}

[numthreads(16, 16, 1)]
void FA_StatsCS(uint3 id : SV_DispatchThreadID, uint3 gid : SV_GroupID, uint3 tid : SV_GroupThreadID)
{
    if (OverallStrength <= 0.0) return;

    const uint lane = tid.y * 16 + tid.x;
    const bool doAwb = AutoWhiteBalance;

    float sceneEVPrev = tex2Dfetch(FA_StateStorage, int2(1, 0)).y;
    float initPrev = tex2Dfetch(FA_StateStorage, int2(1, 0)).x;
    if (!FA_Finite1(sceneEVPrev)) sceneEVPrev = 0.0;
    float sceneLuma = (initPrev > 0.5)
                    ? exp2(clamp(sceneEVPrev, _FA_LOG_MIN, _FA_LOG_MAX))
                    : 0.05;
    float awbBrightMin = lerp(0.08, _FA_AWB_BRIGHT_MIN,
                              smoothstep(0.08, _FA_AWB_BRIGHT_MIN, sceneLuma * 4.0));
    float awbEdgeMin   = lerp(0.002, _FA_AWB_EDGE_MIN,
                              smoothstep(0.002, _FA_AWB_EDGE_MIN, sceneLuma * 8.0));

    float2 halfSize = 0.5 * float2((float)BUFFER_WIDTH, (float)BUFFER_HEIGHT);
    float invDiag2 = 1.0 / (halfSize.x * halfSize.x + halfSize.y * halfSize.y);
    int2 tileBase = int2(id.x * _FA_AWB_TILE, id.y * _FA_AWB_TILE);

    uint localIndex = lane;
    FA_P1Bins[localIndex] = 0u;
    if (localIndex == 0) { FA_P1Valid = 0u; FA_P1Bright = 0u; FA_P1Samples = 0u; }
    barrier();

    const float minLin = exp2(_FA_LOG_MIN);
    const int T = _FA_AWB_TILE;

    float4 acc0 = float4(0.0, 0.0, 0.0, 0.0);
    float4 acc1 = float4(0.0, 0.0, 0.0, 0.0);
    float4 acc2 = float4(0.0, 0.0, 0.0, 0.0);
    float4 acc3 = float4(0.0, 0.0, 0.0, 0.0);
    float4 acc4 = float4(0.0, 0.0, 0.0, 0.0);

    float3 rowC[T + 1];
    float  rowW[T + 1];
    bool   rowV[T + 1];
    float  rowRD[T + 1];
    float3 prevC[T + 1];
    float  prevW[T + 1];
    bool   prevV[T + 1];
    float  prevRD[T + 1];
    float3 nxtC[T + 1];
    bool   colB[T + 1];

    [loop]
    for (int ci = 0; ci <= T; ++ci)
        colB[ci] = (tileBase.x + ci < BUFFER_WIDTH);

    [loop]
    for (int ci = 0; ci <= T; ++ci)
    {
        bool inB = colB[ci] && (tileBase.y < BUFFER_HEIGHT);
        rowC[ci] = inB ? FA_Sanitize(FA_Decode(tex2Dfetch(FA_BackBufferSampler, int2(tileBase.x + ci, tileBase.y)).rgb))
                       : float3(0.0, 0.0, 0.0);
    }
    [loop]
    for (int ci = 0; ci <= T; ++ci)
    {
        bool inB = colB[ci] && (tileBase.y + 1 < BUFFER_HEIGHT);
        nxtC[ci] = inB ? FA_Sanitize(FA_Decode(tex2Dfetch(FA_BackBufferSampler, int2(tileBase.x + ci, tileBase.y + 1)).rgb))
                       : float3(0.0, 0.0, 0.0);
    }

    [loop]
    for (int sj = 0; sj <= T; ++sj)
    {
        bool rowB0 = (tileBase.y + sj < BUFFER_HEIGHT);
        bool rowB1 = (tileBase.y + sj + 1 < BUFFER_HEIGHT);

        [loop]
        for (int si = 0; si <= T; ++si)
        {
            bool inB = rowB0 && colB[si];
            float3 c = inB ? rowC[si] : float3(0.0, 0.0, 0.0);
            float2 offset = float2(tileBase.x + si, tileBase.y + sj) + 0.5 - halfSize;
            float w = inB ? saturate(1.0 - _FA_HIST_WEIGHT_FALLOFF * dot(offset, offset) * invDiag2) : 0.0;
            float Y = dot(c, FA_LUMA);
            float cMax = max(c.r, max(c.g, c.b));
            float cMin = min(c.r, min(c.g, c.b));
            bool valid = inB && (Y > _FA_AWB_DARK_MIN) && (cMax < _FA_AWB_CLIP_MAX);

            float rollApp = inB ? min(1.0 - smoothstep(0.80, 0.97, cMax),
                                      smoothstep(0.0, 0.02, cMin)) : 0.0;
            float wA = w * rollApp;

            bool interior = (si < T) && (sj < T);
            if (interior && inB)
            {
                uint sampleWeight = (uint)(w * _FA_HIST_WEIGHT_SCALE + 0.5);
                atomicAdd(FA_P1Samples, sampleWeight);
                if (cMax > 0.0)
                {
                    int bin = clamp((int)floor((log2(max(Y, minLin)) - _FA_LOG_MIN) * ((float)_FA_HIST_BINS / _FA_LOG_RANGE)), 0, _FA_HIST_BINS - 1);
                    atomicAdd(FA_P1Bins[bin], sampleWeight);
                    atomicAdd(FA_P1Valid, sampleWeight);
                    if (cMax >= _FA_CLIP_MAX) atomicAdd(FA_P1Bright, sampleWeight);
                }

                if (doAwb)
                {
                    bool bR = colB[si + 1] && rowB0;
                    bool bD = colB[si] && rowB1;
                    bool bX = colB[si + 1] && rowB1;
                    float3 cA = c;
                    float nA = 1.0;
                    if (bR) { cA += rowC[si + 1]; nA += 1.0; }
                    if (bD) { cA += nxtC[si];     nA += 1.0; }
                    if (bX) { cA += nxtC[si + 1]; nA += 1.0; }
                    cA = FA_Sanitize(cA / nA);

                    float YA = dot(cA, FA_LUMA);
                    valid = (YA > _FA_AWB_DARK_MIN) && (max(cA.r, max(cA.g, cA.b)) < _FA_AWB_CLIP_MAX);

                    if (valid)
                    {
                        float3 cc = cA;
                        float ccMax = max(cc.r, max(cc.g, cc.b));
                        if (ccMax > _FA_AWB_E1_CAP)
                            cc *= lerp(1.0, _FA_AWB_E1_CAP / ccMax,
                                       saturate((ccMax - _FA_AWB_E1_CAP) * 10.0));
                        float c3r = cc.r * cc.r * cc.r;
                        float c3g = cc.g * cc.g * cc.g;
                        float c3b = cc.b * cc.b * cc.b;
                        float invSum = 1.0 / max(cc.r + cc.g + cc.b, 1.0e-6);
                        float rn = cc.r * invSum;
                        float bn = cc.b * invSum;

                        acc0 += wA * float4(1.0, c3r, c3g, c3b);
                        float rnC = rn - (1.0 / 3.0);
                        float bnC = bn - (1.0 / 3.0);
                        acc3 += wA * float4(0.0, rn, rnC * rnC, bn);
                        acc4 += wA * float4(bnC * bnC, YA, 0.0, 0.0);
                        if (YA >= awbBrightMin)
                        {
                            float cMaxB = max(cA.r, max(cA.g, cA.b));
                            float nu = min(cA.r, min(cA.g, cA.b)) / max(cMaxB, 1.0e-6);
                            float nu2 = nu * nu;
                            acc1 += wA * nu2 * nu2 * float4(cA.r, cA.g, cA.b, 1.0);
                        }
                    }
                    acc4.w += w;
                }
            }
            rowW[si] = w;
            rowV[si] = valid;
            rowRD[si] = rollApp;
        }

        if (doAwb)
        {
            if (sj < T)
            {
                [loop]
                for (int ei = 1; ei <= T; ++ei)
                {
                    if (rowV[ei] && rowV[ei - 1])
                    {
                        float3 dRaw = rowC[ei] - rowC[ei - 1];
                        float dMag = max(abs(dRaw.r), max(abs(dRaw.g), abs(dRaw.b)));
                        if (dMag >= awbEdgeMin)
                        {
                            if (dot(dRaw, FA_LUMA) < 0.0) dRaw = -dRaw;
                            float ew = 0.5 * (rowW[ei] + rowW[ei - 1])
                                     * max(rowRD[ei], rowRD[ei - 1]);
                            acc2 += ew * float4(dRaw.r, dRaw.g, dRaw.b, 1.0);
                            acc3.x += ew * abs(dot(dRaw, FA_LUMA));
                            acc4.z += ew * length(dRaw);
                        }
                    }
                }
            }
            if (sj > 0)
            {
                [loop]
                for (int vi = 0; vi < T; ++vi)
                {
                    if (rowV[vi] && prevV[vi])
                    {
                        float3 dRaw = rowC[vi] - prevC[vi];
                        float dMag = max(abs(dRaw.r), max(abs(dRaw.g), abs(dRaw.b)));
                        if (dMag >= awbEdgeMin)
                        {
                            if (dot(dRaw, FA_LUMA) < 0.0) dRaw = -dRaw;
                            float ew = 0.5 * (rowW[vi] + prevW[vi])
                                     * max(rowRD[vi], prevRD[vi]);
                            acc2 += ew * float4(dRaw.r, dRaw.g, dRaw.b, 1.0);
                            acc3.x += ew * abs(dot(dRaw, FA_LUMA));
                            acc4.z += ew * length(dRaw);
                        }
                    }
                }
            }
        }

        if (sj < T)
        {
            [loop]
            for (int ci = 0; ci <= T; ++ci)
            {
                prevC[ci] = rowC[ci];
                prevW[ci] = rowW[ci];
                prevV[ci] = rowV[ci];
                prevRD[ci] = rowRD[ci];
            }
            [loop]
            for (int ci = 0; ci <= T; ++ci)
                rowC[ci] = nxtC[ci];
            int py = tileBase.y + sj + 2;
            bool rB2 = (py < BUFFER_HEIGHT);
            [loop]
            for (int ci = 0; ci <= T; ++ci)
            {
                nxtC[ci] = (rB2 && colB[ci])
                         ? FA_Sanitize(FA_Decode(tex2Dfetch(FA_BackBufferSampler, int2(tileBase.x + ci, py)).rgb))
                         : float3(0.0, 0.0, 0.0);
            }
        }
    }

    barrier();

    uint count = FA_P1Bins[localIndex];
    if (count != 0u)
        atomicAdd(FA_HistStorage, int2((int)localIndex, 0), count);
    if (localIndex == 0)
    {
        if (FA_P1Valid != 0u) atomicAdd(FA_HistStorage, int2(_FA_HIST_BINS, 0), FA_P1Valid);
        if (FA_P1Bright != 0u) atomicAdd(FA_HistStorage, int2(_FA_HIST_BINS + 1, 0), FA_P1Bright);
        if (FA_P1Samples != 0u) atomicAdd(FA_HistStorage, int2(_FA_HIST_BINS + 2, 0), FA_P1Samples);
    }

    if (doAwb)
    {
        float4 red0 = float4(0.0, 0.0, 0.0, 0.0);
        float4 red1 = float4(0.0, 0.0, 0.0, 0.0);
        float4 red2 = float4(0.0, 0.0, 0.0, 0.0);
        float4 red3 = float4(0.0, 0.0, 0.0, 0.0);
        float4 red4 = float4(0.0, 0.0, 0.0, 0.0);

        FA_AwbRed[lane] = acc0;
        barrier();
        [unroll]
        for (uint s = 128u; s > 0u; s >>= 1)
        {
            if (lane < s) FA_AwbRed[lane] += FA_AwbRed[lane + s];
            barrier();
        }
        if (lane == 0) red0 = FA_AwbRed[0];

        FA_AwbRed[lane] = acc1;
        barrier();
        [unroll]
        for (uint s = 128u; s > 0u; s >>= 1)
        {
            if (lane < s) FA_AwbRed[lane] += FA_AwbRed[lane + s];
            barrier();
        }
        if (lane == 0) red1 = FA_AwbRed[0];

        FA_AwbRed[lane] = acc2;
        barrier();
        [unroll]
        for (uint s = 128u; s > 0u; s >>= 1)
        {
            if (lane < s) FA_AwbRed[lane] += FA_AwbRed[lane + s];
            barrier();
        }
        if (lane == 0) red2 = FA_AwbRed[0];

        FA_AwbRed[lane] = acc3;
        barrier();
        [unroll]
        for (uint s = 128u; s > 0u; s >>= 1)
        {
            if (lane < s) FA_AwbRed[lane] += FA_AwbRed[lane + s];
            barrier();
        }
        if (lane == 0) red3 = FA_AwbRed[0];

        FA_AwbRed[lane] = acc4;
        barrier();
        [unroll]
        for (uint s = 128u; s > 0u; s >>= 1)
        {
            if (lane < s) FA_AwbRed[lane] += FA_AwbRed[lane + s];
            barrier();
        }
        if (lane == 0) red4 = FA_AwbRed[0];

        if (lane == 0)
        {
            int2 storeBase = int2((int)(gid.x * 5u), (int)gid.y);
            tex2Dstore(FA_AwbGroupsStorage, storeBase + int2(0, 0), red0);
            tex2Dstore(FA_AwbGroupsStorage, storeBase + int2(1, 0), red1);
            tex2Dstore(FA_AwbGroupsStorage, storeBase + int2(2, 0), red2);
            tex2Dstore(FA_AwbGroupsStorage, storeBase + int2(3, 0), red3);
            tex2Dstore(FA_AwbGroupsStorage, storeBase + int2(4, 0), red4);
        }
    }
}

[numthreads(256, 1, 1)]
void FA_AwbStateCS(uint3 tid : SV_GroupThreadID)
{
    const uint lane = tid.x;

    if (OverallStrength <= 0.0 || !AutoWhiteBalance)
    {
        if (lane < 4)
            tex2Dstore(FA_AwbStateStorage, int2((int)lane, 0), float4(0.0, 0.0, 0.0, 0.0));
        return;
    }

    const uint awbGX = (uint)_FA_AWB_GX;
    const uint awbGY = (uint)_FA_AWB_GY;
    const uint groupCount = awbGX * awbGY;

    float4 a0 = float4(0.0, 0.0, 0.0, 0.0);
    float4 a1 = float4(0.0, 0.0, 0.0, 0.0);
    float4 a2 = float4(0.0, 0.0, 0.0, 0.0);
    float4 a3 = float4(0.0, 0.0, 0.0, 0.0);
    float4 a4 = float4(0.0, 0.0, 0.0, 0.0);
    for (uint g = lane; g < groupCount; g += 256u)
    {
        uint gx = g % awbGX;
        uint gy = g / awbGX;
        int2 base = int2((int)(gx * 5u), (int)gy);
        a0 += tex2Dfetch(FA_AwbGroupsStorage, base);
        a1 += tex2Dfetch(FA_AwbGroupsStorage, base + int2(1, 0));
        a2 += tex2Dfetch(FA_AwbGroupsStorage, base + int2(2, 0));
        a3 += tex2Dfetch(FA_AwbGroupsStorage, base + int2(3, 0));
        a4 += tex2Dfetch(FA_AwbGroupsStorage, base + int2(4, 0));
    }

    float4 A0 = float4(0.0, 0.0, 0.0, 0.0);
    float4 A1 = float4(0.0, 0.0, 0.0, 0.0);
    float4 A2 = float4(0.0, 0.0, 0.0, 0.0);
    float4 A3 = float4(0.0, 0.0, 0.0, 0.0);
    float4 A4 = float4(0.0, 0.0, 0.0, 0.0);

    FA_AwbRed[lane] = a0;
    barrier();
    [unroll]
    for (uint s = 128u; s > 0u; s >>= 1)
    {
        if (lane < s) FA_AwbRed[lane] += FA_AwbRed[lane + s];
        barrier();
    }
    if (lane == 0) A0 = FA_AwbRed[0];

    FA_AwbRed[lane] = a1;
    barrier();
    [unroll]
    for (uint s = 128u; s > 0u; s >>= 1)
    {
        if (lane < s) FA_AwbRed[lane] += FA_AwbRed[lane + s];
        barrier();
    }
    if (lane == 0) A1 = FA_AwbRed[0];

    FA_AwbRed[lane] = a2;
    barrier();
    [unroll]
    for (uint s = 128u; s > 0u; s >>= 1)
    {
        if (lane < s) FA_AwbRed[lane] += FA_AwbRed[lane + s];
        barrier();
    }
    if (lane == 0) A2 = FA_AwbRed[0];

    FA_AwbRed[lane] = a3;
    barrier();
    [unroll]
    for (uint s = 128u; s > 0u; s >>= 1)
    {
        if (lane < s) FA_AwbRed[lane] += FA_AwbRed[lane + s];
        barrier();
    }
    if (lane == 0) A3 = FA_AwbRed[0];

    FA_AwbRed[lane] = a4;
    barrier();
    [unroll]
    for (uint s = 128u; s > 0u; s >>= 1)
    {
        if (lane < s) FA_AwbRed[lane] += FA_AwbRed[lane + s];
        barrier();
    }
    if (lane == 0) A4 = FA_AwbRed[0];

    if (lane == 0)
    {
        FA_AwbMu = (A0.x > 1.0e-6)
                 ? FA_AwbNormLuma(pow(max(A0.yzw / A0.x, float3(0.0, 0.0, 0.0)), 1.0 / 3.0))
                 : float3(1.0, 1.0, 1.0);
        FA_AwbMuInit = FA_AwbMu;
        FA_AwbMuW0 = A0.x;
    }
    barrier();

    for (int irls = 0; irls < 2; ++irls)
    {
        float3 sumWE = float3(0.0, 0.0, 0.0);
        float sumW = 0.0;
        for (uint gI = lane; gI < groupCount; gI += 256u)
        {
            uint gxI = gI % awbGX;
            uint gyI = gI / awbGX;
            float4 Ag = tex2Dfetch(FA_AwbGroupsStorage, int2((int)(gxI * 5u), (int)gyI));
            if (Ag.x > 1.0e-6)
            {
                float3 eg = FA_AwbNormLuma(pow(max(Ag.yzw / Ag.x, float3(0.0, 0.0, 0.0)), 1.0 / 3.0));
                float3 dev = eg - FA_AwbMu;
                float wg = Ag.x / (1.0 + dot(dev, dev) * 44.444);
                sumWE += wg * eg;
                sumW += wg;
            }
        }
        FA_AwbRed[lane] = float4(sumWE, sumW);
        barrier();
        [unroll]
        for (uint sI = 128u; sI > 0u; sI >>= 1)
        {
            if (lane < sI) FA_AwbRed[lane] += FA_AwbRed[lane + sI];
            barrier();
        }
        if (lane == 0)
        {
            FA_AwbMu = (FA_AwbRed[0].w > 1.0e-6 && FA_AwbRed[0].w > 0.05 * FA_AwbMuW0)
                     ? FA_AwbNormLuma(FA_AwbRed[0].xyz / FA_AwbRed[0].w)
                     : FA_AwbMuInit;
        }
        barrier();
    }

    if (lane == 0)
    {
        float aAgg = saturate(AWBAggressiveness);
        float Nw = A0.x;
        float sampledWeight = A4.w;
        float validFraction = Nw / max(sampledWeight, 1.0e-6);
        bool haveScene = (Nw >= 64.0)
                      && ((validFraction >= 0.05) || (Nw >= 1024.0 && validFraction >= 0.01));

        float meanY = A4.y / max(Nw, 1.0e-6);
        float meanRn = A3.y / max(Nw, 1.0e-6);
        float meanBn = A3.w / max(Nw, 1.0e-6);
        float varRn = max(A3.z / max(Nw, 1.0e-6) - (meanRn - (1.0 / 3.0)) * (meanRn - (1.0 / 3.0)), 0.0);
        float varBn = max(A4.x / max(Nw, 1.0e-6) - (meanBn - (1.0 / 3.0)) * (meanBn - (1.0 / 3.0)), 0.0);
        float stdC = sqrt(varRn + varBn);

        float meanChroma = length(float2(meanRn - (1.0 / 3.0), meanBn - (1.0 / 3.0)));
        float chromaRatio = meanChroma / max(stdC, 0.01);
        float uniformCast = smoothstep(0.02, 0.05, meanChroma)
                          * (1.0 - smoothstep(0.02, 0.045, stdC));
        float dominancePenalty = lerp(1.0 - 0.65 * smoothstep(2.0, 4.0, chromaRatio),
                                      1.0, uniformCast);
        float bimodalPenalty = lerp(0.35, 1.0, saturate(chromaRatio / 0.6));

        float countTerm = smoothstep(64.0, 256.0, Nw)
                        * max(smoothstep(0.10, 0.35, validFraction),
                              smoothstep(0.005, 0.02, validFraction) * smoothstep(1024.0, 4096.0, Nw));
        float exposureTerm = smoothstep(0.004, 0.02, meanY) * (1.0 - smoothstep(0.65, 0.92, meanY));
        float edgePresence = smoothstep(16.0, 64.0, A2.w);
        float diversityTerm = smoothstep(0.008, 0.045, stdC) * edgePresence;

        float4 s0 = tex2Dfetch(FA_AwbStateStorage, int2(0, 0));
        float4 s1 = tex2Dfetch(FA_AwbStateStorage, int2(1, 0));
        float4 s2 = tex2Dfetch(FA_AwbStateStorage, int2(2, 0));
        float4 s3 = tex2Dfetch(FA_AwbStateStorage, int2(3, 0));
        if (!FA_Finite1(s0.x) || !FA_Finite1(s0.y) || !FA_Finite1(s0.z) || !FA_Finite1(s0.w) ||
            !FA_Finite1(s1.x) || !FA_Finite1(s1.y) || !FA_Finite1(s1.z) || !FA_Finite1(s1.w) ||
            !FA_Finite1(s2.x) || !FA_Finite1(s2.y) || !FA_Finite1(s2.z) ||
            !FA_Finite1(s3.x) || !FA_Finite1(s3.z) || abs(s2.w - 1.0) > 0.01)
        {
            s0 = float4(0.0, 0.0, 0.0, 0.0);
            s1 = float4(0.0, 0.0, 0.0, 0.0);
            s2 = float4(0.0, 0.0, 0.0, 0.0);
            s3 = float4(0.0, 0.0, 0.0, 0.0);
        }

        float meanYPrev = s1.y;
        float meanRnPrev = s1.z;
        float meanBnPrev = s1.w;
        float3 cur = s0.xyz;
        float confSm = s0.w;
        float holdTimer = s1.x;
        float3 tgt = s2.xyz;
        float recentCutPrev = s3.x;

        float3 e1 = FA_AwbMu;
        float castPresence = smoothstep(0.015, 0.045, meanChroma)
                           * smoothstep(0.35, 0.80, chromaRatio);
        float aggFloor = aAgg * aAgg * max(uniformCast, castPresence) * countTerm;
        float conf1 = 0.0;
        if (max(A0.y, max(A0.z, A0.w)) > 0.0)
        {
            conf1 = FA_AwbPlausibility(e1) * countTerm
                  * exposureTerm * lerp(0.15, 1.0, max(diversityTerm, uniformCast));
            conf1 = max(conf1, aggFloor * exposureTerm);
        }

        float3 e2 = FA_AwbNormLuma(A1.xyz / max(A1.w, 1.0e-4));
        float conf2 = FA_AwbPlausibility(e2)
                    * smoothstep(0.006, 0.04, A1.w / max(Nw, 1.0e-6))
                    * smoothstep(_FA_AWB_E2_MIN, _FA_AWB_E2_FULL, A1.w);
        float flashRatio = meanY / max(meanYPrev, 0.02);
        conf2 *= 1.0 - 0.85 * smoothstep(2.0, 6.0, flashRatio);
        conf2 = max(conf2, aggFloor * smoothstep(0.006, 0.04, A1.w / max(Nw, 1.0e-6))
                              * smoothstep(_FA_AWB_E2_MIN, _FA_AWB_E2_FULL, A1.w));

        float3 e3raw = A2.xyz / max(A2.w, 1.0e-4);
        float meanEdge = A3.x / max(A2.w, 1.0e-4);
        float meanAbsD = A4.z / max(A2.w, 1.0e-4);
        float consistency = length(e3raw) / max(meanAbsD, 1.0e-4);
        float3 e3 = FA_AwbNormLuma(e3raw);
        float conf3 = FA_AwbPlausibility(e3)
                    * smoothstep(0.005, 0.04, A2.w / max(Nw, 1.0e-6))
                    * smoothstep(_FA_AWB_E3_MIN, _FA_AWB_E3_FULL, A2.w)
                    * smoothstep(0.002, 0.015, meanEdge)
                    * (1.0 - smoothstep(0.8, 1.6, meanEdge))
                    * exposureTerm
                    * smoothstep(0.15, 0.45, consistency);
        conf3 = max(conf3, aggFloor * smoothstep(_FA_AWB_E3_MIN, _FA_AWB_E3_FULL, A2.w) * exposureTerm);

        float3 fused = float3(0.0, 0.0, 0.0);
        float fusedConf = 0.0;
        float agreement = 1.0;
        float totalBase = conf1 + conf2 + conf3;
        if (totalBase > 1.0e-4)
        {
            float3 d65 = FA_TempWhiteRGB(6500.0);
            float3 c1 = FA_AwbCorrectionLog(e1, d65);
            float3 c2 = FA_AwbCorrectionLog(e2, d65);
            float3 c3 = FA_AwbCorrectionLog(e3, d65);
            fused = (conf1 * c1 + conf2 * c2 + conf3 * c3) / totalBase;
            fused = clamp(fused, -_FA_AWB_GAIN_LIMIT_HI, _FA_AWB_GAIN_LIMIT_HI);

            float sigma2 = _FA_AWB_AGREEMENT_SIGMA * _FA_AWB_AGREEMENT_SIGMA;
            float devCap = 4.0 * sigma2;
            float d1 = min(dot(c1 - fused, c1 - fused), devCap);
            float d2 = min(dot(c2 - fused, c2 - fused), devCap);
            float d3 = min(dot(c3 - fused, c3 - fused), devCap);
            float spreadW = (conf1 * d1 + conf2 * d2 + conf3 * d3) / totalBase;
            float spreadU = 0.0;
            float wU = 0.0;
            float nv = 0.0;
            if (conf1 > _FA_AWB_SPREAD_MIN) { spreadU += conf1 * d1; wU += conf1; nv += 1.0; }
            if (conf2 > _FA_AWB_SPREAD_MIN) { spreadU += conf2 * d2; wU += conf2; nv += 1.0; }
            if (conf3 > _FA_AWB_SPREAD_MIN) { spreadU += conf3 * d3; wU += conf3; nv += 1.0; }
            spreadU = (wU > 1.0e-6) ? (spreadU / wU) : 0.0;
            float spread = max(spreadW, 0.5 * spreadU);
            agreement = exp(-spread / sigma2);

            float plausFused = FA_AwbPlausibility(FA_AwbNormLuma(exp(-fused)));
            float flatGate = max(smoothstep(0.003, 0.02, stdC), uniformCast);
            fusedConf = saturate(totalBase * 0.8) * agreement * plausFused * flatGate
                      * dominancePenalty * bimodalPenalty;
            fusedConf *= lerp(_FA_AWB_SOLO_DISCOUNT, 1.0, saturate((nv - 1.0) / 2.0));
            fusedConf = max(fusedConf, aggFloor * agreement * flatGate);
        }

        if (!FA_Finite1(fused.x) || !FA_Finite1(fused.y) || !FA_Finite1(fused.z) ||
            !FA_Finite1(fusedConf))
        {
            fused = float3(0.0, 0.0, 0.0);
            fusedConf = 0.0;
        }

        float totalRaw = frametime * 0.001;
        bool stalled = totalRaw > 0.5;
        float total = clamp(totalRaw, 0.001, 0.5);
        int steps = (int)ceil(total / 0.0333);
        float sdt = total / (float)steps;

        float gainLim = lerp(_FA_AWB_GAIN_LIMIT_LOG, _FA_AWB_GAIN_LIMIT_HI, aAgg * aAgg);
        float3 est = clamp(fused * aAgg, -gainLim, gainLim);
        bool evidence = haveScene && (fusedConf > 0.10);

        if (!stalled)
        {
            float histD = tex2Dfetch(FA_StateStorage, int2(2, 0)).x;
            if (!FA_Finite1(histD) || histD < 0.0 || histD > 4.0) histD = 0.0;
            bool hadTarget = s2.w > 0.5;
            bool prevScene = s3.w > 0.5;
            bool sceneCut = false;
            if (haveScene && hadTarget)
            {
                if (!prevScene)
                {
                    sceneCut = true;
                }
                else
                {
                    float lumaJump = abs(meanY - meanYPrev) / max(max(meanY, meanYPrev), 0.02);
                    float chromaJump = abs(meanRn - meanRnPrev) + abs(meanBn - meanBnPrev);
                    sceneCut = (chromaJump > _FA_AWB_CUT_CHROMA)
                            || (lumaJump > 0.40 && histD > 0.30)
                            || (histD > 0.60);
                }
            }

            float recentCut = sceneCut ? 1.0 : recentCutPrev * exp(-total / _FA_AWB_CUT_BOOST_TAU);

            confSm += (fusedConf - confSm) * (1.0 - exp(-total / _FA_AWB_CONF_TAU));
            confSm = saturate(confSm);
            if (sceneCut && fusedConf > confSm)
                confSm = fusedConf;

            if (evidence)
            {
                holdTimer = 0.0;
                float3 err = est - tgt;
                float errMax = max(abs(err.r), max(abs(err.g), abs(err.b)));
                if (errMax > _FA_AWB_DEADBAND)
                {
                    float trust = saturate(agreement) * saturate(confSm);
                    float k = (1.0 - exp(-total / _FA_AWB_TARGET_TAU)) * trust;
                    float tgtCap = _FA_AWB_TARGET_RATE * total * (1.0 + 3.0 * recentCut);
                    tgt += clamp(err * k, -tgtCap, tgtCap);
                }
            }
            else
            {
                holdTimer = min(holdTimer + total, 1.0e6);
                if (holdTimer > _FA_AWB_HOLD_SECONDS)
                    tgt *= exp(-total * _FA_AWB_RELAX_RATE);
            }

            tgt -= dot(tgt, FA_LUMA);
            tgt = clamp(tgt, -gainLim, gainLim);
            tgt -= dot(tgt, FA_LUMA);
            tgt = clamp(tgt, -gainLim, gainLim);

            float tau = lerp(_FA_AWB_CUR_TAU, _FA_AWB_CUT_TAU, recentCut);
            float rateCap = lerp(_FA_AWB_MAX_RATE, _FA_AWB_CUT_RATE, recentCut);
            [loop]
            for (int st = 0; st < steps; ++st)
            {
                float3 delta = tgt - cur;
                float stepCap = rateCap * sdt;
                cur += clamp(delta * (sdt / max(tau, sdt)), -stepCap, stepCap);
                cur -= dot(cur, FA_LUMA);
            }
            cur = clamp(cur, -gainLim, gainLim);
            cur -= dot(cur, FA_LUMA);
            cur = clamp(cur, -gainLim, gainLim);

            if (!FA_Finite1(cur.x) || !FA_Finite1(cur.y) || !FA_Finite1(cur.z))
                cur = float3(0.0, 0.0, 0.0);
            if (!FA_Finite1(confSm)) confSm = 0.0;
            if (!FA_Finite1(holdTimer) || holdTimer < 0.0) holdTimer = _FA_AWB_HOLD_SECONDS;
            if (!FA_Finite1(tgt.x) || !FA_Finite1(tgt.y) || !FA_Finite1(tgt.z))
                tgt = cur;

            tex2Dstore(FA_AwbStateStorage, int2(0, 0), float4(cur, confSm));
            tex2Dstore(FA_AwbStateStorage, int2(1, 0),
                       float4(holdTimer,
                              haveScene ? meanY : meanYPrev,
                              haveScene ? meanRn : meanRnPrev,
                              haveScene ? meanBn : meanBnPrev));
            tex2Dstore(FA_AwbStateStorage, int2(2, 0), float4(tgt, 1.0));
            tex2Dstore(FA_AwbStateStorage, int2(3, 0),
                       float4(recentCut, evidence ? 1.0 : 0.0, agreement,
                              haveScene ? 1.0 : 0.0));
        }

        if (!FA_Finite1(confSm)) confSm = 0.0;
        float3 applied = clamp(cur, -gainLim, gainLim);
        float3 d65White = FA_TempWhiteRGB(6500.0);
        float3 illum = FA_AwbNormLuma(d65White * exp(-applied));
        float3 lmsEstimate = mul(FA_RGB_TO_LMS, illum);
        float3 lmsNeutral = mul(FA_RGB_TO_LMS, d65White);
        float3 awbGain = clamp(lmsNeutral / max(lmsEstimate, float3(1.0e-4, 1.0e-4, 1.0e-4)),
                               0.5, 2.0);

        tex2Dstore(FA_WBStorage, int2(0, 0), float4(awbGain, 0.0));
    }
}

[numthreads(8, 8, 1)]
void FA_HueCS(uint3 id : SV_DispatchThreadID)
{
    if (id.x >= BUFFER_WIDTH || id.y >= BUFFER_HEIGHT)
        return;

    if (OverallStrength <= 0.0)
    {
        tex2Dstore(FA_BStorage, int2(id.xy), float4(0.0, 0.0, 0.0, 0.0));
        return;
    }

    float4 source = tex2Dfetch(FA_BackBufferSampler, int2(id.xy));
    float3 src = FA_Sanitize(FA_Decode(source.rgb));

    float3 wbGain = tex2Dfetch(FA_WBSampler, int2(0, 0)).rgb;
    float3 toneInput = src;
    if (AutoWhiteBalance)
    {
        float3 corrected = FA_WhiteBalance(src, wbGain);
        float srcMax = max(src.r, max(src.g, src.b));
        float correctedMax = max(corrected.r, max(corrected.g, corrected.b));
        float roll = min(1.0 - smoothstep(0.80, 0.97, srcMax),
                         1.0 - smoothstep(0.985, 1.10, correctedMax));
        roll = min(roll, smoothstep(0.0, 0.02, min(src.r, min(src.g, src.b))));
        toneInput = max(src + (corrected - src) * roll, 0.0);
    }

    float3 w = FA_Inset(float3(1.0, 1.0, 1.0));
    float3 x3 = (FA_Inset(toneInput) / w) * ((float)(_FA_LUT_SIZE - 1) / _FA_LUT_DOMAIN);
    float3 curved = clamp(max(FA_Outset(float3(FA_LUTFetch(x3.r), FA_LUTFetch(x3.g), FA_LUTFetch(x3.b)) * w), 0.0), 0.0, 1.0);

    float3 inLab = FA_OklabFromLinear(toneInput);
    float3 lab = FA_OklabFromLinear(curved);

    float inputChroma = length(inLab.yz);
    float hIn = (inputChroma < _FA_EPS_LUMA) ? 0.0 : atan2(inLab.z, inLab.y);

    float theta = 0.0;
    float2 ab = 0.0;
    if (inputChroma >= _FA_EPS_LUMA)
    {
        float curvedChroma = length(lab.yz);
        float inputRelativeChroma = inputChroma / max(inLab.x, _FA_EPS_LUMA);
        float curvedRelativeChroma = curvedChroma / max(lab.x, _FA_EPS_LUMA);
        float saturationRatio = curvedRelativeChroma / max(inputRelativeChroma, _FA_EPS_LUMA);
        float chromaScale = min(1.0, min(saturationRatio, 1.0) / max(saturationRatio, _FA_EPS_RATIO));

        lab.yz *= chromaScale;
        curvedChroma *= chromaScale;

        float h = (curvedChroma < _FA_EPS_LUMA) ? 0.0 : atan2(lab.z, lab.y);
        float delta = FA_WrapAngle(hIn - h);
        float hueWeight = smoothstep(0.0, 0.01, inputChroma)
                        * smoothstep(0.002, 0.012, inputRelativeChroma);
        theta = delta * (HueRestoration / 100.0) * hueWeight;
        ab = lab.yz;
    }

    float cs = cos(theta), sn = sin(theta);
    float3 restored = FA_LinearFromOklab(float3(lab.x, ab.x * cs - ab.y * sn, ab.x * sn + ab.y * cs));

    float3 balanced = restored;
    if (!AutoWhiteBalance)
        balanced = FA_WhiteBalance(restored, wbGain);
    tex2Dstore(FA_BStorage, int2(id.xy), float4(balanced, source.a));
}

float FA_Fp16QuantStep(float c)
{
    c = clamp(c, 0.0, 1.0);
    float e = floor(log2(max(c, 1.0e-8)));
    return clamp(exp2(e - 10.0), 5.9604645e-8, 9.765625e-4);
}

float4 FA_OutputPS(float4 position : SV_Position, float2 texcoord : TEXCOORD0) : SV_Target
{
    float4 originalEncoded = tex2D(FA_BackBufferSampler, texcoord);
    if (OverallStrength <= 0.0)
        return originalEncoded;

    float3 orig = FA_Sanitize(FA_Decode(originalEncoded.rgb));
    float3 curved = tex2D(FA_BSampler, texcoord).rgb;
    float3 lab = FA_OklabFromLinear(curved);

    float L = clamp(lab.x, 0.0, 1.0);
    float C = length(lab.yz);

    float3 outLinear;
    if (C > _FA_EPS_RATIO)
    {
        float h = atan2(lab.z, lab.y);
        float ch = cos(h), sh = sin(h);
        float Cmax = FA_GamutMaxChroma(L, ch, sh);
        float x = C / max(Cmax, _FA_EPS_RATIO);
        float Cp = FA_CompressiveRolloff(x, GamutRolloffStart) * Cmax;

        outLinear = clamp(FA_LinearFromOklab(float3(L, Cp * ch, Cp * sh)), 0.0, 1.0);
    }
    else
    {
        float grey = L * L * L;
        outLinear = float3(grey, grey, grey);
    }

    float3 finalLinear = lerp(orig, outLinear, OverallStrength / 100.0);

    float3 encoded = FA_Encode(clamp(finalLinear, 0.0, 1.0));
    if (Dithering)
    {
        float2 pixel = floor(position.xy);
        float noise = FA_IGN(pixel.x, pixel.y)
                    + FA_IGN(pixel.x + 5.588238, pixel.y + 3.117432) - 1.0;
#if BUFFER_COLOR_BIT_DEPTH == 10
        float3 ditherAmp = float3(1.0 / 1023.0, 1.0 / 1023.0, 1.0 / 1023.0);
#elif BUFFER_COLOR_BIT_DEPTH == 16
        float3 ditherAmp = float3(FA_Fp16QuantStep(encoded.r),
                                  FA_Fp16QuantStep(encoded.g),
                                  FA_Fp16QuantStep(encoded.b));
#else
        float3 ditherAmp = float3(1.0 / 255.0, 1.0 / 255.0, 1.0 / 255.0);
#endif
        float3 taperLo = smoothstep(float3(0.0, 0.0, 0.0), ditherAmp, encoded);
        float3 taperHi = float3(1.0, 1.0, 1.0)
                       - smoothstep(float3(1.0, 1.0, 1.0) - ditherAmp, float3(1.0, 1.0, 1.0), encoded);
        encoded += noise.xxx * ditherAmp * taperLo * taperHi;
    }
    encoded = clamp(encoded, 0.0, 1.0);
    return float4(encoded, originalEncoded.a);
}

technique FlexAgX
{
    pass FlexAgX_StatsPass
    {
        ComputeShader = FA_StatsCS;
        DispatchSizeX = (BUFFER_WIDTH + _FA_AWB_GSIZE - 1) / _FA_AWB_GSIZE;
        DispatchSizeY = (BUFFER_HEIGHT + _FA_AWB_GSIZE - 1) / _FA_AWB_GSIZE;
        DispatchSizeZ = 1;
    }
    pass FlexAgX_StatePass
    {
        ComputeShader = FA_StateCS;
        DispatchSizeX = 1;
        DispatchSizeY = 1;
        DispatchSizeZ = 1;
    }
    pass FlexAgX_AwbStatePass
    {
        ComputeShader = FA_AwbStateCS;
        DispatchSizeX = 1;
        DispatchSizeY = 1;
        DispatchSizeZ = 1;
    }
    pass FlexAgX_HuePass
    {
        ComputeShader = FA_HueCS;
        DispatchSizeX = (BUFFER_WIDTH + 7) / 8;
        DispatchSizeY = (BUFFER_HEIGHT + 7) / 8;
        DispatchSizeZ = 1;
    }
    pass FlexAgX_OutputPass
    {
        VertexShader = FA_FullscreenVS;
        PixelShader = FA_OutputPS;
        VertexCount = 3;
    }
}

#endif
