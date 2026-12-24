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
    ui_tooltip = "Pick the brightness style your game uses. Most games use sRGB, so start there.";
> = 0;

uniform int OutputEncoding <
    ui_category = "Main";
    ui_label = "Monitor Colour Curve";
    ui_type = "combo";
    ui_items = "sRGB\0Gamma 2.2\0";
    ui_tooltip = "Pick the brightness style your monitor uses. Most monitors use sRGB; if unsure, keep this.";
> = 0;

uniform bool AgX <
    ui_category = "Main";
    ui_label = "AgX";
    ui_tooltip = "Gives a softer, film-like look that tames very bright colours and brings out dark detail. Turn off for a plainer image.";
> = true;

uniform float AutoExposure <
    ui_category = "Main";
    ui_label = "Auto Exposure";
    ui_type = "slider";
    ui_min = 0.0; ui_max = 1.5; ui_step = 0.05;
    ui_units = " EV";
    ui_tooltip = "Lets the image brighten or darken on its own, up to this amount. 0 turns it off.";
> = 0.8;

uniform bool Dithering <
    ui_category = "Main";
    ui_label = "Dithering";
    ui_tooltip = "Adds faint grain to smooth areas like skies so they don't show colour stripes. Only works when AgX is on.";
> = true;

uniform bool AutoHighlightKnee <
    ui_category = "Highlights and Shadows";
    ui_label = "Auto Highlights";
    ui_tooltip = "Lets the image decide where bright areas start to fade. Turn off to set it yourself with Highlight Start.";
> = true;

uniform float HighlightKnee <
    ui_category = "Highlights and Shadows";
    ui_label = "Highlight Start";
    ui_type = "slider";
    ui_min = 0.40; ui_max = 0.55; ui_step = 0.01;
    ui_tooltip = "Brightness where bright areas start to fade toward white. Lower = more fading. Only works when Auto Highlights is off and AgX is on.";
> = 0.50;

uniform float ShadowPreservation <
    ui_category = "Highlights and Shadows";
    ui_label = "Shadow Detail";
    ui_type = "slider";
    ui_min = 0.0; ui_max = 100.0; ui_step = 1.0;
    ui_units = "%";
    ui_tooltip = "Brings back detail in the darkest areas so they don't turn solid black. 0% turns it off. Only works when AgX is on.";
> = 100.0;


uniform float GamutRolloffStart <
    ui_category = "Colour";
    ui_label = "Vivid Colour Softening";
    ui_type = "slider";
    ui_min = 0.60; ui_max = 0.95; ui_step = 0.01;
    ui_tooltip = "Softens the most intense colours to fit your screen. Lower = more softening. Only works when AgX is on.";
> = 0.80;

uniform float ColorTemp <
    ui_category = "Colour";
    ui_label = "Colour Temperature";
    ui_type = "slider";
    ui_min = 2000.0; ui_max = 12000.0; ui_step = 50.0;
    ui_units = " K";
    ui_tooltip = "Makes the image warmer (yellow) or cooler (blue). 6500 is neutral. Lower is warmer, higher is cooler.";
> = 6500.0;

uniform float ColorTint <
    ui_category = "Colour";
    ui_label = "Tint";
    ui_type = "slider";
    ui_min = -0.02; ui_max = 0.02; ui_step = 0.001;
    ui_tooltip = "Adds a green or pink tint. 0 is neutral. Slide right for pink, left for green.";
> = 0.0;

uniform bool AutoWhiteBalance <
    ui_category = "Colour";
    ui_label = "Auto White Balance";
    ui_tooltip = "Automatically removes unwanted colour from the lighting, like a yellow indoor glow. Colour Temperature and Tint work on top of it.";
> = false;

uniform float AWBAggressiveness <
    ui_category = "Colour";
    ui_label = "Aggressiveness";
    ui_type = "slider";
    ui_min = 0.0; ui_max = 1.0; ui_step = 0.01;
    ui_tooltip = "How much colour cast Auto White Balance can remove. Low = gentle, high = can fix strong casts. Only works when Auto White Balance is on.";
> = 0.70;

uniform float AWBResponse <
    ui_category = "Colour";
    ui_label = "Adaptation Speed";
    ui_type = "slider";
    ui_min = 0.3; ui_max = 2.5; ui_step = 0.05;
    ui_units = "x";
    ui_tooltip = "How fast the colour correction reacts to lighting changes. Low = slow and smooth, high = quick but may be noticeable. Only works when Auto White Balance is on.";
> = 1.0;

uniform float frametime < source = "frametime"; >;

#define FA_LOG_MIN (-12.47393)
#define FA_LOG_MAX (4.026069)
#define FA_LOG_RANGE (16.499999)
#define FA_LIN_EXP (2.4)
#define FA_NW (0.9965953869)
#define FA_LN2 (0.6931471805599453)
#define FA_SANITIZE_MAX (65504.0)

#define FA_LUT_SIZE (1024)
#define FA_LUT_MIN_EV (-16.47393)
#define FA_LUT_EV_RANGE (20.499999)
#define FA_U_B (0.05126)

#define FA_KNEE_MIN (0.40)
#define FA_KNEE_MAX (0.55)
#define FA_KNEE_TAIL_MAX_EV (2.0)
#define FA_KNEE_E90_LO (-6.0)
#define FA_KNEE_E90_HI (0.0)
#define FA_EGREY_SRGB (-2.5483611)
#define FA_EGREY_GAMMA22 (-2.5275088)

#define FA_HIST_BINS (256)
#define FA_HIST_WEIGHT_SCALE (64.0)
#define FA_HIST_WEIGHT_FALLOFF (0.85)

#define FA_GAIN_LIMIT (3.0)
#define FA_AE_EV_LIMIT_MAX (1.5)
#define FA_GAIN_EV_MIN (-(FA_AE_EV_LIMIT_MAX + FA_GAIN_LIMIT))
#define FA_AE_TAU_HIST (0.30)
#define FA_AE_TAU_BRIGHT (0.40)
#define FA_AE_TAU_DARK (1.20)
#define FA_AE_DEADBAND (0.03)
#define FA_AE_RATE (3.0)
#define FA_AE_RATE_CUT (9.0)
#define FA_AE_CUT_DIST (0.22)
#define FA_AE_CUT_CONFIRM (0.12)
#define FA_AE_CUT_BOOST_TAU (0.55)
#define FA_AE_CUT_SNAP (0.80)
#define FA_AE_KNEE_TAU (0.60)
#define FA_AE_MIN_T (64)
#define FA_AE_CLIP_LO (0.012)
#define FA_AE_CLIP_HI (0.12)
#define FA_AE_KEY_DARK_BIAS (0.60)
#define FA_AE_KEY_DARK_LO (-9.0)
#define FA_AE_KEY_DARK_HI (-4.0)
#define FA_AE_KEY_BRIGHT_BIAS (0.35)
#define FA_AE_KEY_BRIGHT_LO (0.0)
#define FA_AE_KEY_BRIGHT_HI (3.0)
#define FA_AE_TOP_HEADROOM (0.75)
#define FA_AE_TOP_PULL (0.60)
#define FA_AE_TOP_TAU (0.50)
#define FA_AE_TOP_TAU_CUT (0.10)
#define FA_AE_DARK_GATE_LO (-11.5)
#define FA_AE_DARK_GATE_HI (-8.5)
#define FA_AE_P_MID (0.50)
#define FA_AE_P_HIGH (0.90)
#define FA_AE_P_TOP (0.995)
#define FA_CLIP_MAX (0.985)

#define FA_PI (3.14159265358979323846)
#define FA_TWO_PI (6.28318530717958647692)
#define FA_EPS_LUMA (1.0e-4)
#define FA_EPS_RATIO (1.0e-6)

#define FA_AWB_TILE (8)
#define FA_AWB_THREADS (16)
#define FA_AWB_GROUP_SIZE (FA_AWB_THREADS * FA_AWB_TILE)
#define FA_AWB_GROUPS_X (((BUFFER_WIDTH) + FA_AWB_GROUP_SIZE - 1) / FA_AWB_GROUP_SIZE)
#define FA_AWB_GROUPS_Y (((BUFFER_HEIGHT) + FA_AWB_GROUP_SIZE - 1) / FA_AWB_GROUP_SIZE)
#define FA_GLUT_SIZE (1024)
#define FA_AWB_RED_SLOTS (256)
#define FA_AWB_REC (5)
#define FA_AWB_DARK_MIN (0.0015)
#define FA_AWB_BRIGHT_MIN (0.50)
#define FA_AWB_SEEK_K (500.0)
#define FA_AWB_SEEK_FLOOR_K (100.0)
#define FA_AWB_SEEK_FLOOR_W (0.25)
#define FA_AWB_GRAY_K (8.0)
#define FA_AWB_BRIGHT_K (100.0)
#define FA_AWB_EDGE_END_K (100.0)
#define FA_AWB_EDGE_CHROMA_K (625.0)
#define FA_AWB_EDGE_MIN (0.02)
#define FA_AWB_IRLS (3)
#define FA_AWB_POOL_SIGMA_MIN (0.015)
#define FA_AWB_POOL_SIGMA_MAX (0.05)
#define FA_AWB_OUTLIER_MIN (0.004)
#define FA_AWB_MIXED_OUTLIER (0.20)
#define FA_AWB_MIXED_PENALTY (0.60)
#define FA_AWB_COHER_TAU (0.008)
#define FA_AWB_AGREE_SIGMA (0.18)
#define FA_AWB_SIGNIF_LO (0.02)
#define FA_AWB_SIGNIF_HI (0.05)
#define FA_AWB_GAIN_LIMIT_HI (0.5306282510621704)
#define FA_AWB_RANGE_LO (0.12)
#define FA_AWB_RANGE_HI (0.60)
#define FA_AWB_DEADBAND (0.004)
#define FA_AWB_TAU_TARGET (0.85)
#define FA_AWB_TGT_RATE (0.22)
#define FA_AWB_TGT_RATE_CUT (3.0)
#define FA_AWB_TAU_SLOW (2.00)
#define FA_AWB_TAU_FAST (0.75)
#define FA_AWB_TAU_GAP_LO (0.012)
#define FA_AWB_TAU_GAP_HI (0.07)
#define FA_AWB_RATE_CUR (0.25)
#define FA_AWB_RATE_CUT (0.85)
#define FA_AWB_CUT_CONFIRM (0.12)
#define FA_AWB_CUT_CHROMA (0.045)
#define FA_AWB_CUT_LUMA (0.35)
#define FA_AWB_CUT_HIST_LO (0.30)
#define FA_AWB_CUT_HIST_HI (0.55)
#define FA_AWB_CUT_BOOST_TAU (0.60)
#define FA_AWB_CONF_TAU (0.45)
#define FA_AWB_CONF_EVIDENCE (0.08)
#define FA_AWB_CONF_SCALE (0.60)
#define FA_AWB_HOLD_SECONDS (5.0)
#define FA_AWB_RELAX_RATE (0.04)
#define FA_AWB_LUMA_DOT2 (0.561924)

static const float3 FA_LUMA = float3(0.2126, 0.7152, 0.0722);
static const float FA_LUMA_DOT2 = 0.561924;

static const float3x3 FA_RGB_TO_LMS = float3x3(
    0.4122214708, 0.5363325363, 0.0514459929,
    0.2119034982, 0.6806995451, 0.1073969566,
    0.0883024619, 0.2817188376, 0.6299787005);

static const float3x3 FA_LMS_TO_RGB = float3x3(
     4.0767416621, -3.3077115913,  0.2309699292,
    -1.2684380046,  2.6097574011, -0.3413193965,
    -0.0041960863, -0.7034186147,  1.7076147010);

texture2D FA_Hist
{
    Width = FA_HIST_BINS + 3; Height = 1; Format = R32U;
};
storage2D<uint> FA_HistStorage { Texture = FA_Hist; };

texture2D FA_HistPrev
{
    Width = FA_HIST_BINS; Height = 2; Format = R32F;
};
storage2D FA_HistPrevStorage { Texture = FA_HistPrev; };

texture2D FA_State
{
    Width = 3; Height = 1; Format = RGBA32F;
};
storage2D FA_StateStorage { Texture = FA_State; };

texture2D FA_LUT
{
    Width = FA_LUT_SIZE; Height = 1; Format = R32F;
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
    Width = 4; Height = 1; Format = RGBA32F;
};
storage2D FA_WBStorage { Texture = FA_WB; };

sampler2D FA_StateSampler
{
    Texture = FA_State;
    MinFilter = POINT; MagFilter = POINT; MipFilter = POINT;
    AddressU = CLAMP; AddressV = CLAMP;
};

texture2D FA_GamutLut
{
    Width = FA_GLUT_SIZE; Height = FA_GLUT_SIZE; Format = R16F;
};
storage2D FA_GamutLutStorage { Texture = FA_GamutLut; };

sampler2D FA_GamutLutSampler
{
    Texture = FA_GamutLut;
    MinFilter = LINEAR; MagFilter = LINEAR; MipFilter = POINT;
    AddressU = WRAP; AddressV = CLAMP;
};

sampler2D FA_WBSampler
{
    Texture = FA_WB;
    MinFilter = POINT; MagFilter = POINT; MipFilter = POINT;
    AddressU = CLAMP; AddressV = CLAMP;
};

texture2D FA_AwbGroups
{
    Width = FA_AWB_GROUPS_X * FA_AWB_REC; Height = FA_AWB_GROUPS_Y; Format = RGBA32F;
};
storage2D FA_AwbGroupsStorage { Texture = FA_AwbGroups; };

texture2D FA_AwbState
{
    Width = 4; Height = 1; Format = RGBA32F;
};
storage2D FA_AwbStateStorage { Texture = FA_AwbState; };

groupshared uint  FA_HistSh[FA_HIST_BINS];
groupshared float FA_SmSh[FA_HIST_BINS];
groupshared float FA_RefSh[FA_HIST_BINS];
groupshared uint  FA_T;
groupshared float FA_LutSh[FA_LUT_SIZE];
groupshared float FA_StateGain;
groupshared float FA_StateJoin;

groupshared uint FA_P1Bins[FA_HIST_BINS];
groupshared uint FA_P1Valid;
groupshared uint FA_P1Bright;
groupshared uint FA_P1Samples;
groupshared int  FA_UpdateHistRef;
groupshared float4 FA_AwbRed[FA_AWB_RED_SLOTS];
groupshared float2 FA_AwbMu;
groupshared float  FA_AwbMass;
groupshared float  FA_AwbScale;
groupshared float  FA_AwbVarW;
groupshared float  FA_AwbSpread;
groupshared float  FA_AwbOutlier;
groupshared float4 FA_AwbPop[4];
groupshared float  FA_AwbPopW[4];
groupshared float2 FA_AwbGrayMu;
groupshared float  FA_AwbGrayOut;

float FA_SanitizeScalar(float v)
{
    uint bits = asuint(v);
    if ((bits & 0x7F800000u) == 0x7F800000u)
        return (((bits & 0x007FFFFFu) == 0u) && ((bits >> 31) == 0u)) ? FA_SANITIZE_MAX : 0.0;
    return clamp(v, 0.0, FA_SANITIZE_MAX);
}

float3 FA_Sanitize(float3 c)
{
    return float3(FA_SanitizeScalar(c.x), FA_SanitizeScalar(c.y), FA_SanitizeScalar(c.z));
}

float FA_SRGBDecode1(float c)
{
    c = FA_SanitizeScalar(c);
    return (c <= 0.04045) ? (c / 12.92) : pow((c + 0.055) / 1.055, 2.4);
}

float FA_SRGBEncode1(float l)
{
    return (l <= 0.0031308) ? (12.92 * l) : (1.055 * pow(max(l, 0.0), 1.0 / 2.4) - 0.055);
}

float FA_GammaDecode1(float c) { return pow(FA_SanitizeScalar(c), 2.2); }
float FA_GammaEncode1(float l) { return pow(max(l, 0.0), 1.0 / 2.2); }

float FA_InputDecode1(float c)  { return (InputEncoding == 0) ? FA_SRGBDecode1(c) : FA_GammaDecode1(c); }
float FA_OutputEncode1(float l) { return (OutputEncoding == 0) ? FA_SRGBEncode1(l) : FA_GammaEncode1(l); }

float3 FA_Decode(float3 c)
{
    return float3(FA_InputDecode1(c.r), FA_InputDecode1(c.g), FA_InputDecode1(c.b));
}

float3 FA_Encode(float3 c)
{
    return float3(FA_OutputEncode1(c.r), FA_OutputEncode1(c.g), FA_OutputEncode1(c.b));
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

float FA_AgxPolynomialDeriv(float x)
{
    float x2 = x * x;
    float x3 = x2 * x;
    float x4 = x3 * x;
    float x5 = x4 * x;
    return 93.0 * x5 - 200.7 * x4 + 127.84 * x3 - 20.604 * x2 + 0.8596 * x + 0.1191;
}

float FA_AgxToneCurve(float s)
{
    if (s <= 0.0) return 0.0;
    float xs = clamp((log2(s) - FA_LOG_MIN) / FA_LOG_RANGE, 0.0, 1.0);
    return pow(max(FA_AgxPolynomial(xs), 0.0), FA_LIN_EXP) / FA_NW;
}

float FA_AgxToneCurveDeriv(float s)
{
    if (s <= exp2(FA_LOG_MIN) || s >= exp2(FA_LOG_MAX)) return 0.0;
    float xs = (log2(s) - FA_LOG_MIN) / FA_LOG_RANGE;
    float p = max(FA_AgxPolynomial(xs), 0.0);
    return (FA_LIN_EXP * pow(max(p, 1.0e-8), FA_LIN_EXP - 1.0) * FA_AgxPolynomialDeriv(xs))
         / (s * FA_LN2 * FA_LOG_RANGE * FA_NW);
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

float FA_LutIndex(float u, float gainEV)
{
    float raw = (log2(max(u, 1.0e-9)) + gainEV - FA_LUT_MIN_EV)
              * ((float)(FA_LUT_SIZE - 1) / FA_LUT_EV_RANGE);
    raw = FA_Finite1(raw) ? raw : 0.0;
    return clamp(raw, 0.0, (float)(FA_LUT_SIZE - 1));
}

float FA_LUTFetch(float u, float gainEV)
{
    if (!(u > 0.0) || !FA_Finite1(u)) return 0.0;
    float fi = FA_LutIndex(u, gainEV);
    int i0 = clamp((int)fi, 0, FA_LUT_SIZE - 1);
    int i1 = min(i0 + 1, FA_LUT_SIZE - 1);
    float t = fi - (float)i0;
    float v0 = tex2Dfetch(FA_LUTSampler, int2(i0, 0)).r;
    float v1 = tex2Dfetch(FA_LUTSampler, int2(i1, 0)).r;
    return lerp(v0, v1, t);
}

void FA_FillLutSh(uint lane, float gain, float uK, float alpha)
{
    float yB = FA_AgxToneCurve(gain * FA_U_B);
    float secant = yB / FA_U_B;
    float m0 = min(1.0, 3.0 * secant);
    float m1 = min(gain * FA_AgxToneCurveDeriv(gain * FA_U_B), 3.0 * secant);
    float invGain = 1.0 / gain;
    for (uint i = lane; i < FA_LUT_SIZE; i += 256)
    {
        float s = exp2(FA_LUT_MIN_EV + (float)i * (FA_LUT_EV_RANGE / (float)(FA_LUT_SIZE - 1)));
        float u = s * invGain;
        float v = FA_AgxToneCurve(s);
        if (u < FA_U_B)
        {
            float toe = FA_Hermite(u, 0.0, FA_U_B, 0.0, yB, m0, m1);
            v += alpha * (toe - v);
        }
        float w = smoothstep(uK, 1.0, u);
        v = 1.0 - (1.0 - v) * (1.0 - w);
        FA_LutSh[i] = saturate(v);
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
    float L = lab.x;
    float a = lab.y;
    float b = lab.z;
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

float3 FA_Rec2020(float3 rgb)
{
    return float3(
        dot(float3(0.627404, 0.329283, 0.043313), rgb),
        dot(float3(0.069097, 0.919540, 0.011362), rgb),
        dot(float3(0.016391, 0.088013, 0.895595), rgb));
}

float3 FA_FromRec2020(float3 rgb)
{
    return float3(
        dot(float3(1.660491, -0.587641, -0.072850), rgb),
        dot(float3(-0.124550, 1.132900, -0.008349), rgb),
        dot(float3(-0.018151, -0.100579, 1.118730), rgb));
}

float3 FA_Inset(float3 rgb)
{
    return float3(
        dot(float3(0.856627153315983, 0.0951212405381588, 0.0482516061458583), rgb),
        dot(float3(0.137318972929847, 0.761241990602591, 0.101439036467562), rgb),
        dot(float3(0.11189821299995, 0.0767994186031903, 0.811302368396859), rgb));
}

float3 FA_Outset(float3 rgb)
{
    return float3(
        dot(float3(1.1271005818144368, -0.11060664309660323, -0.016493938717834573), rgb),
        dot(float3(-0.1413297634984383, 1.157823702216272, -0.016493938717834257), rgb),
        dot(float3(-0.14132976349843826, -0.11060664309660294, 1.2519364065950405), rgb));
}

float FA_WrapAngle(float a)
{
    return a - FA_TWO_PI * floor((a + FA_PI) / FA_TWO_PI);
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

static const float3 FA_HUE_DIR_A = float3(0.3963377774, -0.1055613458, -0.0894841775);
static const float3 FA_HUE_DIR_B = float3(0.2158037573, -0.0638541728, -1.2914855480);

static const float3x3 FA_LAB_TO_LMSP = float3x3(
    1.0,  0.3963377774,  0.2158037573,
    1.0, -0.1055613458, -0.0638541728,
    1.0, -0.0894841775, -1.2914855480);

static const float3x3 FA_OKLMS_TO_LMSIPT = float3x3(
     0.46845327034093726,  0.59771988134625997, -0.066187650072517062,
    -0.33106476285838904,  1.38051628174066200, -0.049505135803232958,
    -0.070140916942958723, -0.38709946881312923,  1.4574310239989681);

static const float3x3 FA_LMSIPT_TO_IPT = float3x3(
    0.4,    0.4,    0.2,
    4.455, -4.851,  0.396,
    0.8056, 0.3572, -1.1628);

float FA_CubicFirstExit(float a0, float a1, float a2, float a3, float vSign)
{
    float m = max(max(abs(a0), abs(a1)), max(abs(a2), abs(a3)));
    if (!(m > 1.0e-30)) return 1.0e30;
    float n0 = a0 / m;
    float n1 = a1 / m;
    float n2 = a2 / m;
    float n3 = a3 / m;
    float r0 = 1.0e30;
    float r1 = 1.0e30;
    float r2 = 1.0e30;
    if (abs(n3) < 1.0e-10)
    {
        if (abs(n2) < 1.0e-10)
        {
            if (abs(n1) > 1.0e-10) r0 = -n0 / n1;
        }
        else
        {
            float disc = n1 * n1 - 4.0 * n2 * n0;
            if (disc >= 0.0)
            {
                float sq = sqrt(disc);
                r0 = (-n1 - sq) / (2.0 * n2);
                r1 = (-n1 + sq) / (2.0 * n2);
            }
        }
    }
    else
    {
        float b = n2 / n3;
        float c = n1 / n3;
        float d = n0 / n3;
        float p = c - b * b / 3.0;
        float q = 2.0 * b * b * b / 27.0 - b * c / 3.0 + d;
        float disc = q * q * 0.25 + p * p * p / 27.0;
        if (disc > 0.0)
        {
            float sq = sqrt(disc);
            r0 = FA_SignedCbrt(-q * 0.5 + sq) + FA_SignedCbrt(-q * 0.5 - sq) - b / 3.0;
        }
        else
        {
            float pp = min(p, 0.0);
            float mm = 2.0 * sqrt(-pp / 3.0);
            float arg = (pp < -1.0e-12) ? clamp(3.0 * q / (pp * mm), -1.0, 1.0) : 1.0;
            float phiA = acos(arg) / 3.0;
            r0 = mm * cos(phiA) - b / 3.0;
            r1 = mm * cos(phiA - FA_TWO_PI / 3.0) - b / 3.0;
            r2 = mm * cos(phiA - 2.0 * FA_TWO_PI / 3.0) - b / 3.0;
        }
    }
    float best = 1.0e30;
    [unroll]
    for (int k = 0; k < 3; ++k)
    {
        float r = (k == 0) ? r0 : ((k == 1) ? r1 : r2);
        if (r > 1.0e-7 && r < best && FA_Finite1(r))
        {
            [unroll]
            for (int it = 0; it < 2; ++it)
            {
                float fr = ((n3 * r + n2) * r + n1) * r + n0;
                float dr = (3.0 * n3 * r + 2.0 * n2) * r + n1;
                r -= (abs(dr) > 1.0e-9) ? (fr / dr) : 0.0;
            }
            if (r > 1.0e-7 && r < best && FA_Finite1(r))
            {
                float dr = (3.0 * n3 * r + 2.0 * n2) * r + n1;
                if (vSign * dr > 0.0) best = r;
            }
        }
    }
    return best;
}

float FA_CmaxExact(float L, float hue)
{
    if (L <= FA_EPS_LUMA || L >= 1.0 - FA_EPS_LUMA) return 0.0;
    float ch = cos(hue);
    float sh = sin(hue);
    float3 d = FA_HUE_DIR_A * ch + FA_HUE_DIR_B * sh;
    float3 d2 = d * d;
    float3 d3 = d2 * d;
    float3 md1 = mul(FA_LMS_TO_RGB, d);
    float3 md2 = mul(FA_LMS_TO_RGB, d2);
    float3 md3 = mul(FA_LMS_TO_RGB, d3);
    float L2 = L * L;
    float L3 = L2 * L;
    float best = FA_CubicFirstExit(L3 - 1.0, 3.0 * L2 * md1.x, 3.0 * L * md2.x, md3.x, 1.0);
    best = min(best, FA_CubicFirstExit(L3, 3.0 * L2 * md1.x, 3.0 * L * md2.x, md3.x, -1.0));
    best = min(best, FA_CubicFirstExit(L3 - 1.0, 3.0 * L2 * md1.y, 3.0 * L * md2.y, md3.y, 1.0));
    best = min(best, FA_CubicFirstExit(L3, 3.0 * L2 * md1.y, 3.0 * L * md2.y, md3.y, -1.0));
    best = min(best, FA_CubicFirstExit(L3 - 1.0, 3.0 * L2 * md1.z, 3.0 * L * md2.z, md3.z, 1.0));
    best = min(best, FA_CubicFirstExit(L3, 3.0 * L2 * md1.z, 3.0 * L * md2.z, md3.z, -1.0));
    return clamp(best, 0.0, 0.5);
}

float3 FA_IPTFromLab(float3 lab)
{
    float3 lmsP = mul(FA_LAB_TO_LMSP, lab);
    float3 lms = lmsP * lmsP * lmsP;
    float3 lmsI = mul(FA_OKLMS_TO_LMSIPT, lms);
    float3 lmsIp = sign(lmsI) * pow(abs(lmsI), 0.43);
    return mul(FA_LMSIPT_TO_IPT, lmsIp);
}

float FA_IGN(float x, float y)
{
    return frac(52.9829189 * frac(0.06711056 * x + 0.00583715 * y));
}

float FA_Fp16QuantStep(float c)
{
    c = clamp(c, 0.0, 1.0);
    float e = floor(log2(max(c, 1.0e-8)));
    return clamp(exp2(e - 10.0), 5.9604645e-8, 9.765625e-4);
}

float2 FA_BlackbodyXY(float tempK)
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
    return float2(x, y);
}

float3 FA_TempWhiteRGB(float tempK)
{
    float2 xy = FA_BlackbodyXY(tempK);
    float invY = 1.0 / max(xy.y, 1.0e-4);
    float X = xy.x * invY;
    float Z = (1.0 - xy.x - xy.y) * invY;

    float3 w = float3(
        3.2406255 * X - 1.5372080 - 0.4986286 * Z,
       -0.9689307 * X + 1.8757561 + 0.0415175 * Z,
        0.0557101 * X - 0.2040211 + 1.0569959 * Z);
    w = max(w, 0.0);
    return w / max(dot(w, FA_LUMA), 1.0e-6);
}

static const float3x3 FA_CAT16 = float3x3(
    0.401288, 0.650173, -0.051461,
    -0.250268, 1.204414, 0.045854,
    -0.002079, 0.048952, 0.953127);

static const float3x3 FA_CAT16_INV = float3x3(
    1.8620678551, -1.0112546305, 0.1491867754,
    0.3875265432, 0.6214474419, -0.0089739852,
    -0.0158414988, -0.034122938, 1.0499644369);

float FA_CtLocusU(float t)
{
    return ((((((((((((((-3.0852951366346874e-06 * t + -5.3495444576812805e-06) * t + 2.7393791493803553e-05) * t + -1.0088836113957005e-05) * t + -4.310723049510559e-05) * t + 7.372462352675893e-05) * t + -9.327023349187081e-05) * t + 0.00011349615842848038) * t + -8.203180214952772e-05) * t + -0.0001850212154378659) * t + 0.0014147811462581908) * t + -0.005248886959028086) * t + 0.0076992391085675335) * t + 0.06386028617275384) * t + 0.23753032561014217);
}

float FA_CtLocusV(float t)
{
    return ((((((((((((((1.5688121273668865e-05 * t + -6.891365989652472e-06) * t + -6.84085214274815e-05) * t + 8.0373994324698e-05) * t + 5.896038324621314e-06) * t + -6.0392020761682874e-05) * t + 0.00014497930940178105) * t + -0.0003855402572362549) * t + 0.0008062101677342563) * t + -0.0013494720002853835) * t + 0.00093333487241207) * t + 0.004542825235257887) * t + -0.020215188370907435) * t + 0.032826684524396944) * t + 0.34179572320517543);
}

float FA_CtLocusUd(float t)
{
    return (((((((((((((-4.3194131912885624e-05 * t + -6.954407794985665e-05) * t + 0.00032872549792564265) * t + -0.00011097719725352705) * t + -0.00043107230495105595) * t + 0.0006635216117408303) * t + -0.0007461618679349665) * t + 0.0007944731089993627) * t + -0.0004921908128971663) * t + -0.0009251060771893296) * t + 0.005659124585032763) * t + -0.015746660877084255) * t + 0.015398478217135067) * t + 0.06386028617275384);
}

float FA_CtLocusVd(float t)
{
    return (((((((((((((0.0002196336978313641 * t + -8.958775786548213e-05) * t + -0.0008209022571297781) * t + 0.000884113937571678) * t + 5.8960383246213144e-05) * t + -0.0005435281868551459) * t + 0.0011598344752142484) * t + -0.002698781800653784) * t + 0.004837261006405538) * t + -0.006747360001426918) * t + 0.00373333948964828) * t + 0.013628475705773663) * t + -0.04043037674181487) * t + 0.032826684524396944);
}

float FA_CtEnvGreen(float k)
{
    return ((((((3.8624896450558306 * k + -9.211745497518404) * k + 7.46404768437825) * k + -2.7246702904077282) * k + 0.659895651254735) * k + 0.15082235441725245) * k + 0.0039812970560258445);
}

float3 FA_CtUVToXYZ(float2 uv)
{
    float d = 6.0 * uv.x - 24.0 * uv.y + 12.0;
    float x = 9.0 * uv.x / d;
    float y = 6.0 * uv.y / d;
    return float3(x / y, 1.0, (1.0 - x - y) / y);
}

float2 FA_CtTargetUV()
{
    float kelvin = clamp(ColorTemp, 2000.0, 12000.0);
    float mired = 1000000.0 / kelvin;
    float t = (mired - 291.66666666666669) * 0.0048;
    float tRef = (153.84615384615384 - 291.66666666666669) * 0.0048;
    float duv = -clamp(ColorTint, -0.02, 0.02);
    float offset = duv;
    if (duv > 0.0)
    {
        float env = FA_CtEnvGreen((kelvin - 2000.0) * 0.0001);
        offset = duv * env / (env * 0.98 + duv);
    }
    float2 tangent = float2(FA_CtLocusUd(t) * 0.0048, FA_CtLocusVd(t) * 0.0048);
    float2 perp = float2(-tangent.y, tangent.x) / sqrt(max(dot(tangent, tangent), 1.0e-20));
    perp = (perp.y < 0.0) ? -perp : perp;
    float2 uvLocus = float2(FA_CtLocusU(t), FA_CtLocusV(t));
    float2 uvRef = float2(FA_CtLocusU(tRef), FA_CtLocusV(tRef));
    return float2(0.1978300066, 0.31221333) + (uvLocus - uvRef) + perp * offset;
}

void FA_ColourTempMatrix(out float3 row0, out float3 row1, out float3 row2)
{
    row0 = float3(1.0, 0.0, 0.0);
    row1 = float3(0.0, 1.0, 0.0);
    row2 = float3(0.0, 0.0, 1.0);
    if (ColorTemp == 6500.0 && ColorTint == 0.0)
        return;
    float kelvin = clamp(ColorTemp, 2000.0, 12000.0);
    if (!(kelvin > 0.0))
        return;
    float3 xyzTarget = FA_CtUVToXYZ(FA_CtTargetUV());
    float3 xyzD65 = FA_CtUVToXYZ(float2(0.1978300066, 0.31221333));
    float3 lmsTarget = mul(FA_CAT16, xyzTarget);
    float3 lmsD65 = mul(FA_CAT16, xyzD65);
    float3 gain = clamp(lmsTarget / lmsD65, 0.05, 20.0);
    if (!FA_Finite1(gain.x) || !FA_Finite1(gain.y) || !FA_Finite1(gain.z))
        return;
    float a00 = 1.8620678551 * gain.x;
    float a01 = -1.0112546305 * gain.y;
    float a02 = 0.1491867754 * gain.z;
    float a10 = 0.3875265432 * gain.x;
    float a11 = 0.6214474419 * gain.y;
    float a12 = -0.0089739852 * gain.z;
    float a20 = -0.0158414988 * gain.x;
    float a21 = -0.034122938 * gain.y;
    float a22 = 1.0499644369 * gain.z;
    float3 m0 = float3(0.401288, 0.650173, -0.051461);
    float3 m1 = float3(-0.250268, 1.204414, 0.045854);
    float3 m2 = float3(-0.002079, 0.048952, 0.953127);
    row0 = a00 * m0 + a01 * m1 + a02 * m2;
    row1 = a10 * m0 + a11 * m1 + a12 * m2;
    row2 = a20 * m0 + a21 * m1 + a22 * m2;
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

float3 FA_AwbNeutralize(float3 v)
{
    return v - FA_LUMA * (dot(v, FA_LUMA) / FA_LUMA_DOT2);
}

void FA_AwbChroma(float3 c, out float rn, out float bn, out float rho2)
{
    float s = max(c.r + c.g + c.b, 1.0e-6);
    rn = c.r / s;
    bn = c.b / s;
    float rnC = rn - 0.333333343;
    float bnC = bn - 0.333333343;
    rho2 = rnC * rnC + bnC * bnC;
}

void FA_AwbEdgeAccum(float3 cA, float3 cB, float wA, float wB,
                     float rnA, float bnA, float refR, float refB, float edgeMin,
                     inout float4 accDir)
{
    float rnB;
    float bnB;
    float rhoB2;
    FA_AwbChroma(cB, rnB, bnB, rhoB2);
    float3 dRaw = cB - cA;
    if (dot(dRaw, FA_LUMA) < 0.0) dRaw = -dRaw;
    float dMag = length(dRaw);
    if (dMag < edgeMin) return;
    float dA2 = (rnA - refR) * (rnA - refR) + (bnA - refB) * (bnA - refB);
    float dB2 = (rnB - refR) * (rnB - refR) + (bnB - refB) * (bnB - refB);
    float dChroma2 = (rnB - rnA) * (rnB - rnA) + (bnB - bnA) * (bnB - bnA);
    float gate = exp(-FA_AWB_EDGE_END_K * 0.5 * (dA2 + dB2) - FA_AWB_EDGE_CHROMA_K * dChroma2);
    float ew = 0.5 * (wA + wB) * gate;
    accDir += ew * float4(dRaw.r, dRaw.g, dRaw.b, 1.0);
}

float FA_AwbTanh(float x)
{
    return 1.0 - 2.0 / (exp2(2.0 * x * 1.4426950408889634) + 1.0);
}

float FA_AwbPlausibility(float3 e)
{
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
    bool cctValid = (cct > 1667.0 && cct < 25000.0);

    float cctPlaus = cctValid
                   ? (0.65 + 0.35 * smoothstep(2000.0, 3400.0, cct)
                              * (1.0 - smoothstep(14000.0, 26000.0, cct)))
                   : 0.0;

    float duvPlaus = 0.0;
    if (cctValid)
    {
        float2 xy = FA_BlackbodyXY(cct);
        float duv = length(float2(x - xy.x, y - xy.y));
        duvPlaus = 1.0 - smoothstep(0.020, 0.055, duv);
    }

    float3 logE = log(max(e, 1.0e-6));
    float chroma = length(logE - dot(logE, FA_LUMA));
    float chromaPlaus = 1.0 - 0.35 * smoothstep(0.55, 1.25, chroma);
    return saturate(cctPlaus * chromaPlaus * duvPlaus);
}

float3 FA_AwbCorrectionLog(float3 e, float3 refWhite)
{
    float3 corr = refWhite / max(e, 1.0e-4);
    corr /= max(dot(corr, FA_LUMA), 1.0e-6);
    float3 l = log(max(corr, 1.0e-6));
    l = FA_AwbNeutralize(l);
    return l;
}

float4 FA_ReduceSum(uint lane, float4 value)
{
    FA_AwbRed[lane] = value;
    barrier();
    [unroll]
    for (uint s = 128u; s > 0u; s >>= 1)
    {
        if (lane < s) FA_AwbRed[lane] += FA_AwbRed[lane + s];
        barrier();
    }
    return FA_AwbRed[0];
}

float3 FA_StatsLoad(int2 p)
{
    if (p.x < 0 || p.y < 0 || p.x >= BUFFER_WIDTH || p.y >= BUFFER_HEIGHT)
        return float3(0.0, 0.0, 0.0);
    return FA_Sanitize(FA_Decode(tex2Dfetch(FA_BackBufferSampler, p).rgb));
}

float FA_StatsWeight(int2 p, float2 halfSize, float invDiag2)
{
    float2 offset = p + 0.5 - halfSize;
    return saturate(1.0 - FA_HIST_WEIGHT_FALLOFF * dot(offset, offset) * invDiag2);
}

float FA_StatsRollWeight(float3 c)
{
    float cMax = max(c.r, max(c.g, c.b));
    float cMin = min(c.r, min(c.g, c.b));
    return min(1.0 - smoothstep(0.80, 0.97, cMax), smoothstep(0.0, 0.02, cMin));
}

bool FA_StatsAverageValid(float3 a)
{
    return (dot(a, FA_LUMA) > FA_AWB_DARK_MIN) && (max(a.r, max(a.g, a.b)) < FA_CLIP_MAX);
}

float3 FA_StatsTileAverage(float3 self, float3 right, float3 below, float3 diag,
                           bool hasRight, bool hasBelow, bool hasDiag)
{
    float3 cA = self;
    float nA = 1.0;
    if (hasRight) { cA += right; nA += 1.0; }
    if (hasBelow) { cA += below; nA += 1.0; }
    if (hasDiag) { cA += diag; nA += 1.0; }
    return FA_Sanitize(cA / nA);
}

[numthreads(16, 16, 1)]
void FA_StatsCS(uint3 id : SV_DispatchThreadID, uint3 gid : SV_GroupID, uint3 tid : SV_GroupThreadID)
{
    const uint lane = tid.y * 16 + tid.x;
    const bool awbEnabled = AutoWhiteBalance;

    float4 sceneState = tex2Dfetch(FA_StateStorage, int2(1, 0));
    float sceneEV = FA_Finite1(sceneState.y) ? sceneState.y : 0.0;
    float sceneLuma = (sceneState.x > 0.5) ? exp2(clamp(sceneEV, FA_LOG_MIN, FA_LOG_MAX)) : 0.05;
    float awbBrightMin = lerp(0.08, FA_AWB_BRIGHT_MIN, smoothstep(0.08, FA_AWB_BRIGHT_MIN, sceneLuma * 4.0));
    float awbEdgeMin = lerp(0.002, FA_AWB_EDGE_MIN, smoothstep(0.002, FA_AWB_EDGE_MIN, sceneLuma * 8.0));

    float3 d65White = FA_TempWhiteRGB(6500.0);
    float2 refSeek = float2(1.0, 1.0);
    if (awbEnabled)
    {
        float4 awbTgt4 = tex2Dfetch(FA_AwbStateStorage, int2(1, 0));
        float3 awbTgt = FA_Finite1(awbTgt4.x) ? awbTgt4.xyz : float3(0.0, 0.0, 0.0);
        awbTgt = clamp(awbTgt, -FA_AWB_GAIN_LIMIT_HI, FA_AWB_GAIN_LIMIT_HI);
        float3 illumRef = FA_AwbNormLuma(d65White * exp(-awbTgt));
        float sRef = max(illumRef.r + illumRef.g + illumRef.b, 1.0e-6);
        refSeek = float2(illumRef.r / sRef, illumRef.b / sRef);
    }

    float2 halfSize = 0.5 * float2(BUFFER_WIDTH, BUFFER_HEIGHT);
    float invDiag2 = 1.0 / (halfSize.x * halfSize.x + halfSize.y * halfSize.y);
    const int2 tileBase = int2(id.x * FA_AWB_TILE, id.y * FA_AWB_TILE);

    FA_P1Bins[lane] = 0u;
    if (lane == 0) { FA_P1Valid = 0u; FA_P1Bright = 0u; FA_P1Samples = 0u; }
    barrier();

    const float minLin = exp2(FA_LOG_MIN);

    float4 acc0 = float4(0.0, 0.0, 0.0, 0.0);
    float4 acc1 = float4(0.0, 0.0, 0.0, 0.0);
    float4 acc2 = float4(0.0, 0.0, 0.0, 0.0);
    float4 acc3 = float4(0.0, 0.0, 0.0, 0.0);
    float4 acc4 = float4(0.0, 0.0, 0.0, 0.0);

    float3 rowA[10];
    float3 rowB[10];
    float3 rowC[10];
    [unroll]
    for (int k0 = 0; k0 < 10; ++k0)
    {
        rowA[k0] = float3(0.0, 0.0, 0.0);
        rowB[k0] = float3(0.0, 0.0, 0.0);
        rowC[k0] = float3(0.0, 0.0, 0.0);
    }

    if (awbEnabled)
    {
        [unroll]
        for (int k1 = 0; k1 < 10; ++k1)
        {
            rowA[k1] = FA_StatsLoad(tileBase + int2(k1, 0));
            rowB[k1] = FA_StatsLoad(tileBase + int2(k1, 1));
        }
    }

    [loop]
    for (int sj = 0; sj < FA_AWB_TILE; ++sj)
    {
        if (awbEnabled)
        {
            [unroll]
            for (int k2 = 0; k2 < 10; ++k2)
                rowC[k2] = FA_StatsLoad(tileBase + int2(k2, sj + 2));
        }
        else
        {
            [unroll]
            for (int k3 = 0; k3 < FA_AWB_TILE; ++k3)
                rowA[k3] = FA_StatsLoad(tileBase + int2(k3, sj));
        }

        [unroll]
        for (int si = 0; si < FA_AWB_TILE; ++si)
        {
            const int2 p = tileBase + int2(si, sj);
            const bool inBounds = (p.x >= 0) && (p.y >= 0) && (p.x < BUFFER_WIDTH) && (p.y < BUFFER_HEIGHT);
            float3 c = rowA[si];
            float w = inBounds ? FA_StatsWeight(p, halfSize, invDiag2) : 0.0;
            float Y = dot(c, FA_LUMA);
            float cMax = max(c.r, max(c.g, c.b));
            float rollWeight = inBounds ? FA_StatsRollWeight(c) : 0.0;
            float wA = w * rollWeight;

            if (inBounds)
            {
                uint sampleWeight = (uint)(w * FA_HIST_WEIGHT_SCALE + 0.5);
                atomicAdd(FA_P1Samples, sampleWeight);
                if (cMax > 0.0)
                {
                    float binF = (log2(max(Y, minLin)) - FA_LOG_MIN) * ((float)FA_HIST_BINS / FA_LOG_RANGE);
                    binF = FA_Finite1(binF) ? binF : 0.0;
                    int bin = clamp((int)floor(binF), 0, FA_HIST_BINS - 1);
                    atomicAdd(FA_P1Bins[bin], sampleWeight);
                    atomicAdd(FA_P1Valid, sampleWeight);
                    if (cMax >= FA_CLIP_MAX) atomicAdd(FA_P1Bright, sampleWeight);
                }

                if (awbEnabled)
                {
                    float3 c10 = rowA[si + 1];
                    float3 c01 = rowB[si];
                    float3 c11 = rowB[si + 1];
                    float3 c20 = rowA[si + 2];
                    float3 c21 = rowB[si + 2];
                    float3 c02 = rowC[si];
                    float3 c12 = rowC[si + 1];
                    bool hasRight = (p.x + 1 < BUFFER_WIDTH);
                    bool hasBelow = (p.y + 1 < BUFFER_HEIGHT);
                    bool hasDiag = hasRight && hasBelow;
                    float3 cA = FA_StatsTileAverage(c, c10, c01, c11, hasRight, hasBelow, hasDiag);
                    bool validSelf = FA_StatsAverageValid(cA);
                    float YA = dot(cA, FA_LUMA);

                    acc4.x += w;
                    acc4.y += wA;
                    if (cMax >= FA_CLIP_MAX) acc4.z += w;

                    float rnA = 0.0;
                    float bnA = 0.0;
                    float rhoA2 = 0.0;

                    if (validSelf)
                    {
                        FA_AwbChroma(cA, rnA, bnA, rhoA2);
                        acc4.w += wA * YA;

                        float d2ref = (rnA - refSeek.x) * (rnA - refSeek.x)
                                    + (bnA - refSeek.y) * (bnA - refSeek.y);

                        float bandMid = smoothstep(0.02, 0.05, YA)
                                      * (1.0 - smoothstep(0.85, 0.97, cMax));
                        float wS = wA * (bandMid * exp(-FA_AWB_SEEK_K * d2ref)
                                       + FA_AWB_SEEK_FLOOR_W * exp(-FA_AWB_SEEK_FLOOR_K * rhoA2));
                        acc0 += wS * float4(1.0, rnA, bnA, d2ref);

                        float bandG = smoothstep(0.010, 0.025, YA)
                                    * (1.0 - smoothstep(0.75, 0.95, YA));
                        float wG = wA * bandG * exp(-FA_AWB_GRAY_K * rhoA2);
                        acc1 += wG * float4(1.0, rnA, bnA, rhoA2);

                        float wB = wA * smoothstep(awbBrightMin, awbBrightMin + 0.10, YA)
                                 * exp(-FA_AWB_BRIGHT_K * d2ref);
                        acc2 += wB * float4(1.0, rnA, bnA, d2ref);
                    }

                    if (hasRight && validSelf)
                    {
                        float3 cB = FA_StatsTileAverage(c10, c20, c11, c21,
                            (p.x + 2 < BUFFER_WIDTH), (p.y + 1 < BUFFER_HEIGHT),
                            (p.x + 2 < BUFFER_WIDTH) && (p.y + 1 < BUFFER_HEIGHT));
                        if (FA_StatsAverageValid(cB))
                            FA_AwbEdgeAccum(cA, cB, wA,
                                FA_StatsWeight(p + int2(1, 0), halfSize, invDiag2) * FA_StatsRollWeight(cB),
                                rnA, bnA, refSeek.x, refSeek.y, awbEdgeMin, acc3);
                    }

                    if (hasBelow && validSelf)
                    {
                        float3 cB = FA_StatsTileAverage(c01, c11, c02, c12,
                            (p.x + 1 < BUFFER_WIDTH), (p.y + 2 < BUFFER_HEIGHT),
                            (p.x + 1 < BUFFER_WIDTH) && (p.y + 2 < BUFFER_HEIGHT));
                        if (FA_StatsAverageValid(cB))
                            FA_AwbEdgeAccum(cA, cB, wA,
                                FA_StatsWeight(p + int2(0, 1), halfSize, invDiag2) * FA_StatsRollWeight(cB),
                                rnA, bnA, refSeek.x, refSeek.y, awbEdgeMin, acc3);
                    }
                }
            }
        }

        if (awbEnabled)
        {
            [unroll]
            for (int k4 = 0; k4 < 10; ++k4)
            {
                rowA[k4] = rowB[k4];
                rowB[k4] = rowC[k4];
            }
        }
    }

    barrier();

    uint count = FA_P1Bins[lane];
    if (count != 0u)
        atomicAdd(FA_HistStorage, int2((int)lane, 0), count);
    if (lane == 0)
    {
        if (FA_P1Valid != 0u) atomicAdd(FA_HistStorage, int2(FA_HIST_BINS, 0), FA_P1Valid);
        if (FA_P1Bright != 0u) atomicAdd(FA_HistStorage, int2(FA_HIST_BINS + 1, 0), FA_P1Bright);
        if (FA_P1Samples != 0u) atomicAdd(FA_HistStorage, int2(FA_HIST_BINS + 2, 0), FA_P1Samples);
    }

    if (awbEnabled)
    {
        float4 red0 = FA_ReduceSum(lane, acc0);
        float4 red1 = FA_ReduceSum(lane, acc1);
        float4 red2 = FA_ReduceSum(lane, acc2);
        float4 red3 = FA_ReduceSum(lane, acc3);
        float4 red4 = FA_ReduceSum(lane, acc4);

        if (lane == 0)
        {
            int2 storeBase = int2((int)(gid.x * FA_AWB_REC), (int)gid.y);
            tex2Dstore(FA_AwbGroupsStorage, storeBase + int2(0, 0), red0);
            tex2Dstore(FA_AwbGroupsStorage, storeBase + int2(1, 0), red1);
            tex2Dstore(FA_AwbGroupsStorage, storeBase + int2(2, 0), red2);
            tex2Dstore(FA_AwbGroupsStorage, storeBase + int2(3, 0), red3);
            tex2Dstore(FA_AwbGroupsStorage, storeBase + int2(4, 0), red4);
        }
    }
}

[numthreads(256, 1, 1)]
void FA_StateCS(uint3 tid : SV_GroupThreadID)
{
    const uint lane = tid.x;

    if (lane < FA_HIST_BINS)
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
        FA_T = tex2Dfetch(FA_HistStorage, int2(FA_HIST_BINS, 0)).x;
        histBright = tex2Dfetch(FA_HistStorage, int2(FA_HIST_BINS + 1, 0)).x;
        histSamples = tex2Dfetch(FA_HistStorage, int2(FA_HIST_BINS + 2, 0)).x;
    }
    barrier();

    if (lane < FA_HIST_BINS)
        tex2Dstore(FA_HistStorage, int2((int)lane, 0), 0u);
    if (lane < 3)
        tex2Dstore(FA_HistStorage, int2(FA_HIST_BINS + (int)lane, 0), 0u);

    float frameTime = frametime / 1000.0;
    bool stalled = frameTime > 0.5;
    float total = clamp(frameTime, 0.001, 0.5);
    bool haveFrame = (FA_T >= (uint)FA_AE_MIN_T) && !stalled;
    float invT = 1.0 / (float)FA_T;
    float histBlend = 1.0 - exp(-total / FA_AE_TAU_HIST);

    if (lane < FA_HIST_BINS && haveFrame)
    {
        float fresh = (float)FA_HistSh[lane] * invT;
        FA_SmSh[lane] = lerp(FA_SmSh[lane], fresh, histBlend);
    }
    barrier();

    if (lane == 0)
    {
        FA_UpdateHistRef = 0;

        float histSum = 0.0;
        [loop]
        for (int i = 0; i < FA_HIST_BINS; ++i)
            histSum += FA_SmSh[i];
        if (!FA_Finite1(histSum) || histSum < 0.0) histSum = 0.0;

        float pMid = FA_LOG_MAX;
        float pHigh = FA_LOG_MAX;
        float pTop = FA_LOG_MAX;
        if (histSum > 1.0e-4)
        {
            const float binWidth = FA_LOG_RANGE / (float)FA_HIST_BINS;
            const float norm = 1.0 / histSum;
            float cumulative = 0.0;
            bool foundMid = false;
            bool foundHigh = false;
            bool foundTop = false;
            [loop]
            for (int i = 0; i < FA_HIST_BINS; ++i)
            {
                float h = FA_SmSh[i] * norm;
                if (h <= 0.0) continue;
                float previous = cumulative;
                cumulative += h;
                if (!foundMid && cumulative >= FA_AE_P_MID)
                {
                    pMid = FA_LOG_MIN + ((float)i + saturate((FA_AE_P_MID - previous) / max(h, 1.0e-8))) * binWidth;
                    foundMid = true;
                }
                if (!foundHigh && cumulative >= FA_AE_P_HIGH)
                {
                    pHigh = FA_LOG_MIN + ((float)i + saturate((FA_AE_P_HIGH - previous) / max(h, 1.0e-8))) * binWidth;
                    foundHigh = true;
                }
                if (!foundTop && cumulative >= FA_AE_P_TOP)
                {
                    pTop = FA_LOG_MIN + ((float)i + saturate((FA_AE_P_TOP - previous) / max(h, 1.0e-8))) * binWidth;
                    foundTop = true;
                }
            }
            if (!foundMid) { pMid = FA_LOG_MAX; pHigh = FA_LOG_MAX; }
            else if (!foundHigh) { pHigh = pMid; }
            if (!foundTop) pTop = FA_LOG_MAX;
        }

        float refDist = 0.0;
        if (FA_T > 0u)
        {
            [loop]
            for (int i = 0; i < FA_HIST_BINS; ++i)
            {
                float fresh = (float)FA_HistSh[i] * invT;
                refDist += abs(fresh - FA_RefSh[i]);
            }
        }
        float histDistance = 0.5 * refDist;
        if (!FA_Finite1(histDistance)) histDistance = 0.0;

        float4 old0 = tex2Dfetch(FA_StateStorage, int2(0, 0));
        float4 old1 = tex2Dfetch(FA_StateStorage, int2(1, 0));
        if (!FA_Finite1(old0.x) || !FA_Finite1(old0.y) || !FA_Finite1(old0.z) || !FA_Finite1(old0.w) ||
            !FA_Finite1(old1.x) || !FA_Finite1(old1.y) || !FA_Finite1(old1.z) || !FA_Finite1(old1.w))
        {
            old0 = float4(0.0, 0.50, 0.0, 0.0);
            old1 = float4(0.0, 0.0, 0.0, FA_LOG_MAX);
        }
        float exposureEV = old0.x;
        float knee = clamp(old0.y, FA_KNEE_MIN, FA_KNEE_MAX);
        float cutTimer = old0.z;
        float cutBoost = old0.w;
        bool initialised = old1.x > 0.5;

        bool cutEvent = false;
        if (haveFrame)
        {
            cutTimer = (histDistance > FA_AE_CUT_DIST) ? cutTimer + total : 0.0;
            if (cutTimer >= FA_AE_CUT_CONFIRM)
            {
                cutEvent = true;
                cutTimer = 0.0;
                cutBoost = 1.0;
                FA_UpdateHistRef = 1;
            }
            else
            {
                cutBoost *= exp(-total / FA_AE_CUT_BOOST_TAU);
                FA_UpdateHistRef = (histDistance <= FA_AE_CUT_DIST) ? 1 : 0;
            }
        }

        float pTopSm = clamp(old1.w, FA_LOG_MIN, FA_LOG_MAX);
        if (haveFrame && !initialised)
        {
            pTopSm = pTop;
        }
        else if (haveFrame)
        {
            float topTau = cutEvent ? FA_AE_TOP_TAU_CUT : FA_AE_TOP_TAU;
            pTopSm += (pTop - pTopSm) * (1.0 - exp(-total / topTau));
        }

        float brightFraction = (histSamples > 0u) ? saturate((float)histBright / (float)histSamples) : 0.0;
        float clipFactor = 1.0 - smoothstep(FA_AE_CLIP_LO, FA_AE_CLIP_HI, brightFraction);
        float eGrey = (OutputEncoding == 0) ? FA_EGREY_SRGB : FA_EGREY_GAMMA22;
        float darkGate = smoothstep(FA_AE_DARK_GATE_LO, FA_AE_DARK_GATE_HI, pMid);

        float keyBias = -FA_AE_KEY_DARK_BIAS * (1.0 - smoothstep(FA_AE_KEY_DARK_LO, FA_AE_KEY_DARK_HI, pMid))
                      - FA_AE_KEY_BRIGHT_BIAS * smoothstep(FA_AE_KEY_BRIGHT_LO, FA_AE_KEY_BRIGHT_HI, pMid);
        float targetEV = eGrey - pMid + keyBias;
        if (targetEV < 0.0) targetEV *= clipFactor;
        float predictedTop = pTopSm + targetEV;
        targetEV -= FA_AE_TOP_PULL * max(predictedTop - (FA_LOG_MAX - FA_AE_TOP_HEADROOM), 0.0);
        if (targetEV > 0.0) targetEV *= darkGate;
        targetEV = clamp(targetEV, -AutoExposure, AutoExposure);
        if (!FA_Finite1(targetEV)) targetEV = 0.0;

        float eHi = pHigh + clamp(pTopSm - pHigh, 0.0, FA_KNEE_TAIL_MAX_EV);
        float kneeRaw = lerp(FA_KNEE_MIN, FA_KNEE_MAX, saturate((eHi - FA_KNEE_E90_LO) / (FA_KNEE_E90_HI - FA_KNEE_E90_LO)));

        if (haveFrame && !initialised)
        {
            exposureEV = targetEV;
            knee = kneeRaw;
            initialised = true;
        }
        else if (haveFrame)
        {
            if (cutEvent)
            {
                float snapCap = FA_AE_RATE_CUT * total;
                exposureEV += clamp((targetEV - exposureEV) * FA_AE_CUT_SNAP, -snapCap, snapCap);
            }

            float rateCap = lerp(FA_AE_RATE, FA_AE_RATE_CUT, saturate(cutBoost));
            int steps = (int)ceil(total / 0.0333);
            float dt = total / (float)steps;
            [loop]
            for (int st = 0; st < steps; ++st)
            {
                float err = targetEV - exposureEV;
                if (abs(err) > FA_AE_DEADBAND)
                {
                    float tau = (targetEV < exposureEV) ? FA_AE_TAU_BRIGHT : FA_AE_TAU_DARK;
                    float prevEV = exposureEV;
                    exposureEV += err * (1.0 - exp(-dt / tau));
                    float maxStep = rateCap * dt;
                    exposureEV = clamp(exposureEV, prevEV - maxStep, prevEV + maxStep);
                }
            }
            if (AutoHighlightKnee)
                knee += (kneeRaw - knee) * (1.0 - exp(-total / FA_AE_KNEE_TAU));
        }

        if (!FA_Finite1(exposureEV)) exposureEV = targetEV;

        float gainEV = clamp(exposureEV, -AutoExposure, AutoExposure);
        gainEV = clamp(gainEV, FA_GAIN_EV_MIN, FA_LOG_MAX);

        tex2Dstore(FA_StateStorage, int2(0, 0), float4(exposureEV, knee, cutTimer, cutBoost));
        tex2Dstore(FA_StateStorage, int2(1, 0), float4(initialised ? 1.0 : 0.0, pMid, clipFactor, pTopSm));
        tex2Dstore(FA_StateStorage, int2(2, 0), float4(histDistance, saturate(cutBoost), gainEV, 1.0));

        float buildKnee = AutoHighlightKnee ? clamp(knee, FA_KNEE_MIN, FA_KNEE_MAX)
                                            : clamp(HighlightKnee, FA_KNEE_MIN, FA_KNEE_MAX);

        FA_StateGain = exp2(gainEV);
        FA_StateJoin = buildKnee;

        float3 ctRow0;
        float3 ctRow1;
        float3 ctRow2;
        FA_ColourTempMatrix(ctRow0, ctRow1, ctRow2);
        tex2Dstore(FA_WBStorage, int2(0, 0), float4(ctRow0, 0.0));
        tex2Dstore(FA_WBStorage, int2(1, 0), float4(ctRow1, 0.0));
        tex2Dstore(FA_WBStorage, int2(2, 0), float4(ctRow2, 0.0));
    }
    barrier();

    if (lane < FA_HIST_BINS)
        tex2Dstore(FA_HistPrevStorage, int2((int)lane, 0), float4(FA_SmSh[lane], 0.0, 0.0, 0.0));
    if (lane < FA_HIST_BINS && FA_UpdateHistRef != 0 && FA_T > 0u)
    {
        float fresh = (float)FA_HistSh[lane] * invT;
        tex2Dstore(FA_HistPrevStorage, int2((int)lane, 1), float4(fresh, 0.0, 0.0, 0.0));
    }

    FA_FillLutSh(lane, FA_StateGain, FA_StateJoin, saturate(ShadowPreservation / 100.0));
    barrier();

    for (uint i = lane; i < FA_LUT_SIZE; i += 256)
        tex2Dstore(FA_LUTStorage, int2((int)i, 0), float4(FA_LutSh[i], 0.0, 0.0, 0.0));
}


bool FA_AwbGroupPoint(uint kind, float4 rec, float2 refCh, out float w, out float2 gm)
{
    w = rec.x;
    gm = float2(0.0, 0.0);
    if (!(w > 1.0e-6)) return false;
    if (kind != 3)
    {
        gm = rec.yz / w;
        return all(gm > -10.0) && all(gm < 10.0)
            && FA_Finite1(gm.x) && FA_Finite1(gm.y);
    }
    float3 dSum = rec.yzw;
    float Yd = dot(dSum, FA_LUMA);
    if (!(Yd > 1.0e-6)) return false;
    float3 e = dSum / Yd;
    float ssum = max(e.r + e.g + e.b, 1.0e-6);
    gm = float2(e.r / ssum, e.b / ssum);
    return FA_Finite1(gm.x) && FA_Finite1(gm.y);
}

void FA_AwbPool(uint lane, uint kind, uint groupsX, uint groupCount, float2 refCh)
{
    bool chromaKind = (kind != 3);

    float4 init = float4(0.0, 0.0, 0.0, 0.0);
    for (uint g = lane; g < groupCount; g += 256u)
    {
        uint gx = g % groupsX;
        uint gy = g / groupsX;
        int2 base = int2((int)(gx * FA_AWB_REC), (int)gy);
        float4 rec = tex2Dfetch(FA_AwbGroupsStorage, base + int2((int)kind, 0));
        float w;
        float2 gm;
        if (FA_AwbGroupPoint(kind, rec, refCh, w, gm))
        {
            float vg = 0.0;
            if (chromaKind)
            {
                float d2g = (gm.x - refCh.x) * (gm.x - refCh.x) + (gm.y - refCh.y) * (gm.y - refCh.y);
                vg = max(rec.w / w - d2g, 0.0);
            }
            init += float4(w, w * gm.x, w * gm.y, w * vg);
        }
    }
    float4 tot = FA_ReduceSum(lane, init);
    if (lane == 0)
    {
        float mass = max(tot.x, 1.0e-6);
        FA_AwbMass = mass;
        FA_AwbMu = tot.yz / mass;
        FA_AwbVarW = max(tot.w / mass, 0.0);
    }
    barrier();

    float4 dev = float4(0.0, 0.0, 0.0, 0.0);
    for (uint g2 = lane; g2 < groupCount; g2 += 256u)
    {
        uint gx2 = g2 % groupsX;
        uint gy2 = g2 / groupsX;
        int2 base2 = int2((int)(gx2 * FA_AWB_REC), (int)gy2);
        float4 rec2 = tex2Dfetch(FA_AwbGroupsStorage, base2 + int2((int)kind, 0));
        float w2;
        float2 gm2;
        if (FA_AwbGroupPoint(kind, rec2, refCh, w2, gm2))
        {
            float dx = gm2.x - FA_AwbMu.x;
            float dy = gm2.y - FA_AwbMu.y;
            dev.x += w2 * (dx * dx + dy * dy);
        }
    }
    float4 devTot = FA_ReduceSum(lane, dev);
    if (lane == 0)
        FA_AwbScale = clamp(0.7 * sqrt(max(devTot.x / FA_AwbMass, 0.0)),
                            FA_AWB_POOL_SIGMA_MIN, FA_AWB_POOL_SIGMA_MAX);
    barrier();

    [unroll]
    for (uint it = 0; it < FA_AWB_IRLS; ++it)
    {
        float4 acc = float4(0.0, 0.0, 0.0, 0.0);
        for (uint g3 = lane; g3 < groupCount; g3 += 256u)
        {
            uint gx3 = g3 % groupsX;
            uint gy3 = g3 / groupsX;
            int2 base3 = int2((int)(gx3 * FA_AWB_REC), (int)gy3);
            float4 rec3 = tex2Dfetch(FA_AwbGroupsStorage, base3 + int2((int)kind, 0));
            float w3;
            float2 gm3;
            if (FA_AwbGroupPoint(kind, rec3, refCh, w3, gm3))
            {
                float dx = gm3.x - FA_AwbMu.x;
                float dy = gm3.y - FA_AwbMu.y;
                float d2 = dx * dx + dy * dy;
                float wt = w3 / (1.0 + d2 / (FA_AwbScale * FA_AwbScale));
                acc += float4(wt, wt * gm3.x, wt * gm3.y, wt * d2);
            }
        }
        float4 tot3 = FA_ReduceSum(lane, acc);
        if (lane == 0)
            FA_AwbMu = tot3.yz / max(tot3.x, 1.0e-6);
        barrier();
    }

    float4 fin = float4(0.0, 0.0, 0.0, 0.0);
    float outThr = max(9.0 * FA_AwbScale * FA_AwbScale, FA_AWB_OUTLIER_MIN);
    for (uint g4 = lane; g4 < groupCount; g4 += 256u)
    {
        uint gx4 = g4 % groupsX;
        uint gy4 = g4 / groupsX;
        int2 base4 = int2((int)(gx4 * FA_AWB_REC), (int)gy4);
        float4 rec4 = tex2Dfetch(FA_AwbGroupsStorage, base4 + int2((int)kind, 0));
        float w4;
        float2 gm4;
        if (FA_AwbGroupPoint(kind, rec4, refCh, w4, gm4))
        {
            float dx = gm4.x - FA_AwbMu.x;
            float dy = gm4.y - FA_AwbMu.y;
            float d2 = dx * dx + dy * dy;
            float wt = w4 / (1.0 + d2 / (FA_AwbScale * FA_AwbScale));
            fin.x += wt * d2;
            fin.y += wt;
            if (d2 > outThr) fin.z += w4;
        }
    }
    float4 finTot = FA_ReduceSum(lane, fin);
    if (lane == 0)
    {
        FA_AwbSpread = finTot.x / max(finTot.y, 1.0e-6);
        FA_AwbOutlier = finTot.z / max(FA_AwbMass, 1.0e-6);
    }
    barrier();
}

[numthreads(256, 1, 1)]
void FA_AwbStateCS(uint3 tid : SV_GroupThreadID)
{
    const uint lane = tid.x;

    if (!AutoWhiteBalance)
    {
        if (lane < 4)
            tex2Dstore(FA_AwbStateStorage, int2((int)lane, 0), float4(0.0, 0.0, 0.0, 0.0));
        return;
    }

    const uint groupsX = (uint)FA_AWB_GROUPS_X;
    const uint groupsY = (uint)FA_AWB_GROUPS_Y;
    const uint groupCount = groupsX * groupsY;
    const float3 d65White = FA_TempWhiteRGB(6500.0);

    float4 tgtIn4 = tex2Dfetch(FA_AwbStateStorage, int2(1, 0));
    float3 tgtIn = FA_Finite1(tgtIn4.x) ? tgtIn4.xyz : float3(0.0, 0.0, 0.0);
    tgtIn = clamp(tgtIn, -FA_AWB_GAIN_LIMIT_HI, FA_AWB_GAIN_LIMIT_HI);
    float3 illumRef = FA_AwbNormLuma(d65White * exp(-tgtIn));
    float sRef = max(illumRef.r + illumRef.g + illumRef.b, 1.0e-6);
    const float2 refSeek = float2(illumRef.r / sRef, illumRef.b / sRef);

    float4 accMeta = float4(0.0, 0.0, 0.0, 0.0);
    for (uint gm = lane; gm < groupCount; gm += 256u)
    {
        uint gmx = gm % groupsX;
        uint gmy = gm / groupsX;
        int2 baseM = int2((int)(gmx * FA_AWB_REC), (int)gmy);
        accMeta += tex2Dfetch(FA_AwbGroupsStorage, baseM + int2(4, 0));
    }
    float4 meta = FA_ReduceSum(lane, accMeta);

    float WU = max(meta.y, 1.0e-6);
    float meanY = meta.w / WU;

    [unroll]
    for (uint k = 0; k < 4; ++k)
    {
        float2 refCh = (k == 1) ? float2(0.333333343, 0.333333343) : refSeek;
        FA_AwbPool(lane, k, groupsX, groupCount, refCh);
        if (lane == 0)
        {
            float conf = 0.0;
            float3 corr = float3(0.0, 0.0, 0.0);
            float iv = 0.0;
            if (FA_AwbMass > 1.0e-6)
            {
                float2 mu = FA_AwbMu;
                float gn = max(1.0 - mu.x - mu.y, 1.0e-4);
                float3 e = FA_AwbNormLuma(float3(mu.x, gn, mu.y));
                float plaus = FA_AwbPlausibility(e);
                float frac = FA_AwbMass / WU;
                float suff = (k == 2) ? smoothstep(0.002, 0.02, frac)
                                      : smoothstep(0.01, 0.08, frac);
                float nPer = max(FA_AwbMass / (float)groupCount, 1.0e-6);
                float excess = max(FA_AwbSpread - 3.0 * FA_AwbVarW / nPer, 0.0);
                float coher = exp(-excess / FA_AWB_COHER_TAU);
                float outlierOk = 1.0 - 0.7 * smoothstep(0.15, 0.45, FA_AwbOutlier);
                conf = plaus * suff * max(coher, 0.15) * outlierOk;
                corr = FA_AwbCorrectionLog(e, d65White);
                iv = FA_AwbMass / max(FA_AwbVarW, 1.0e-6);
                if (k == 1)
                {
                    FA_AwbGrayMu = mu;
                    FA_AwbGrayOut = FA_AwbOutlier;
                }
            }
            FA_AwbPop[k] = float4(corr, conf);
            FA_AwbPopW[k] = max(iv, 1.0);
        }
        barrier();
    }

    float agree = 1.0;
    float fusedConf = 0.0;
    float3 fused = float3(0.0, 0.0, 0.0);
    float grayOut = 0.0;

    if (lane == 0)
    {
        grayOut = FA_AwbGrayOut;
        float ivMax = max(max(FA_AwbPopW[0], FA_AwbPopW[1]),
                          max(FA_AwbPopW[2], FA_AwbPopW[3]));
        float confSum = 0.0;
        float wSum = 0.0;
        float3 wcorr = float3(0.0, 0.0, 0.0);
        [unroll]
        for (uint f = 0; f < 4; ++f)
        {
            float wF = FA_AwbPop[f].w * sqrt(FA_AwbPopW[f] / max(ivMax, 1.0));
            FA_AwbPopW[f] = wF;
            confSum += FA_AwbPop[f].w;
            wSum += wF;
            wcorr += wF * FA_AwbPop[f].xyz;
        }
        if (wSum > 1.0e-6)
        {
            fused = wcorr / wSum;
            float acc = 0.0;
            [unroll]
            for (uint f2 = 0; f2 < 4; ++f2)
            {
                float3 d = FA_AwbPop[f2].xyz - fused;
                acc += FA_AwbPop[f2].w * dot(d, d);
            }
            agree = exp(-acc / max(confSum, 1.0e-6)
                        / (FA_AWB_AGREE_SIGMA * FA_AWB_AGREE_SIGMA));
        }

        float plausF = FA_AwbPlausibility(FA_AwbNormLuma(d65White * exp(-fused)));
        fusedConf = saturate(confSum) * agree * plausF;
        fusedConf *= smoothstep(FA_AWB_SIGNIF_LO, FA_AWB_SIGNIF_HI, length(fused));
        fusedConf *= smoothstep(0.004, 0.02, meanY)
                   * (1.0 - smoothstep(0.65, 0.92, meanY));
        if (grayOut > FA_AWB_MIXED_OUTLIER)
            fusedConf *= FA_AWB_MIXED_PENALTY;

        if (!FA_Finite1(fused.x) || !FA_Finite1(fused.y) || !FA_Finite1(fused.z) ||
            !FA_Finite1(fusedConf) || !FA_Finite1(agree))
        {
            fused = float3(0.0, 0.0, 0.0);
            fusedConf = 0.0;
            agree = 1.0;
        }
    }
    barrier();

    bool haveScene = (meta.y >= 64.0) && (meta.y >= 0.02 * max(meta.x, 1.0e-6))
                   && (meanY > FA_AWB_DARK_MIN);
    float frameTime = frametime * 0.001;
    bool stalled = frameTime > 0.5;
    float total = clamp(frameTime, 0.001, 0.5);
    float response = clamp(AWBResponse, 0.3, 2.5);
    bool evidence = haveScene && (fusedConf > FA_AWB_CONF_EVIDENCE);

    float aggCap = lerp(FA_AWB_RANGE_LO, FA_AWB_RANGE_HI, saturate(AWBAggressiveness));
    float estMag = length(fused);
    float3 estC = (estMag > 1.0e-6)
                ? fused * (aggCap * FA_AwbTanh(estMag / aggCap) / estMag)
                : float3(0.0, 0.0, 0.0);

    if (lane == 0)
    {
        float4 s0 = tex2Dfetch(FA_AwbStateStorage, int2(0, 0));
        float4 s1 = tex2Dfetch(FA_AwbStateStorage, int2(1, 0));
        float4 s2 = tex2Dfetch(FA_AwbStateStorage, int2(2, 0));
        float4 s3 = tex2Dfetch(FA_AwbStateStorage, int2(3, 0));
        if (!FA_Finite1(s0.x) || !FA_Finite1(s0.y) || !FA_Finite1(s0.z) || !FA_Finite1(s0.w) ||
            !FA_Finite1(s1.x) || !FA_Finite1(s1.y) || !FA_Finite1(s1.z) || !FA_Finite1(s1.w) ||
            !FA_Finite1(s2.x) || !FA_Finite1(s2.y) || !FA_Finite1(s2.z) || !FA_Finite1(s2.w) ||
            !FA_Finite1(s3.x) || !FA_Finite1(s3.y) || !FA_Finite1(s3.z) || !FA_Finite1(s3.w))
        {
            s0 = float4(0.0, 0.0, 0.0, 0.0);
            s1 = float4(0.0, 0.0, 0.0, 0.0);
            s2 = float4(FA_AWB_HOLD_SECONDS, 0.0, 0.0, 0.0);
            s3 = float4(0.0, 0.0, 0.0, 0.0);
        }

        float3 cur = s0.xyz;
        float confSm = saturate(s0.w);
        float3 tgt = s1.xyz;
        float cutTimer = max(s1.w, 0.0);
        float holdTimer = max(s2.x, 0.0);
        float meanYPrev = s2.y;
        float grayRnPrev = s2.z;
        float grayBnPrev = s2.w;
        float recentCut = saturate(s3.x);
        bool hadTarget = (s3.y > 0.5);
        bool hadScene = (s3.w > 0.5);

        if (!stalled)
        {
            float histDistance = tex2Dfetch(FA_StateStorage, int2(2, 0)).x;
            if (!FA_Finite1(histDistance) || histDistance < 0.0 || histDistance > 4.0)
                histDistance = 0.0;

            bool jump = false;
            if (haveScene && hadScene && hadTarget)
            {
                float lumaJump = abs(meanY - meanYPrev)
                               / max(max(meanY, meanYPrev), 0.02);
                float chromaJump = abs(FA_AwbGrayMu.x - grayRnPrev)
                                 + abs(FA_AwbGrayMu.y - grayBnPrev);
                jump = (chromaJump > FA_AWB_CUT_CHROMA)
                    || (lumaJump > FA_AWB_CUT_LUMA && histDistance > FA_AWB_CUT_HIST_LO)
                    || (histDistance > FA_AWB_CUT_HIST_HI);
            }
            cutTimer = jump ? (cutTimer + total) : 0.0;
            bool cutEvent = cutTimer >= FA_AWB_CUT_CONFIRM;
            if (cutEvent) cutTimer = 0.0;
            if (cutEvent) recentCut = 1.0;
            else recentCut *= exp(-total / FA_AWB_CUT_BOOST_TAU);

            confSm += (fusedConf - confSm) * (1.0 - exp(-total / FA_AWB_CONF_TAU));
            confSm = saturate(confSm);
            if (cutEvent && fusedConf > confSm) confSm = fusedConf;

            if (evidence)
            {
                holdTimer = 0.0;
                float3 eff = estC * clamp(fusedConf / FA_AWB_CONF_SCALE, 0.15, 1.0);
                float3 err = eff - tgt;
                if (length(err) > FA_AWB_DEADBAND)
                {
                    float trust = saturate(agree) * confSm;
                    float k = (1.0 - exp(-total / (FA_AWB_TAU_TARGET / response))) * trust;
                    float capRate = FA_AWB_TGT_RATE
                                  * (1.0 + (FA_AWB_TGT_RATE_CUT - 1.0) * recentCut)
                                  * response * total;
                    tgt += clamp(err * k, -capRate, capRate);
                }
            }
            else
            {
                holdTimer = min(holdTimer + total, 1.0e6);
                if (holdTimer > FA_AWB_HOLD_SECONDS)
                    tgt *= exp(-total * FA_AWB_RELAX_RATE);
            }
            tgt = clamp(FA_AwbNeutralize(tgt), -FA_AWB_GAIN_LIMIT_HI, FA_AWB_GAIN_LIMIT_HI);

            float gap = length(tgt - cur);
            float gapS = saturate((gap - FA_AWB_TAU_GAP_LO)
                                  / (FA_AWB_TAU_GAP_HI - FA_AWB_TAU_GAP_LO));
            gapS = gapS * gapS * (3.0 - 2.0 * gapS);
            float tau = lerp(FA_AWB_TAU_SLOW, FA_AWB_TAU_FAST, gapS) / response;
            float rate = lerp(FA_AWB_RATE_CUR, FA_AWB_RATE_CUT, recentCut) * response;
            int steps = (int)ceil(total / 0.0333);
            float sdt = total / (float)steps;
            [loop]
            for (int st = 0; st < steps; ++st)
            {
                float3 delta = tgt - cur;
                float stepCap = rate * sdt;
                cur += clamp(delta * (sdt / max(tau, sdt)), -stepCap, stepCap);
                cur = clamp(FA_AwbNeutralize(cur), -FA_AWB_GAIN_LIMIT_HI, FA_AWB_GAIN_LIMIT_HI);
            }

            if (!FA_Finite1(cur.x) || !FA_Finite1(cur.y) || !FA_Finite1(cur.z))
                cur = float3(0.0, 0.0, 0.0);
            if (!FA_Finite1(confSm)) confSm = 0.0;
            if (!FA_Finite1(holdTimer) || holdTimer < 0.0) holdTimer = FA_AWB_HOLD_SECONDS;
            if (!FA_Finite1(tgt.x) || !FA_Finite1(tgt.y) || !FA_Finite1(tgt.z))
                tgt = cur;

            tex2Dstore(FA_AwbStateStorage, int2(0, 0), float4(cur, confSm));
            tex2Dstore(FA_AwbStateStorage, int2(1, 0), float4(tgt, cutTimer));
            tex2Dstore(FA_AwbStateStorage, int2(2, 0),
                       float4(holdTimer,
                              haveScene ? meanY : meanYPrev,
                              haveScene ? FA_AwbGrayMu.x : grayRnPrev,
                              haveScene ? FA_AwbGrayMu.y : grayBnPrev));
            tex2Dstore(FA_AwbStateStorage, int2(3, 0),
                       float4(recentCut, evidence ? 1.0 : 0.0, agree,
                              haveScene ? 1.0 : 0.0));
        }

        float3 applied = clamp(cur, -FA_AWB_GAIN_LIMIT_HI, FA_AWB_GAIN_LIMIT_HI);
        float3 illum = FA_AwbNormLuma(d65White * exp(-applied));
        float3 lmsEstimate = mul(FA_RGB_TO_LMS, illum);
        float3 lmsNeutral = mul(FA_RGB_TO_LMS, d65White);
        float3 awbGain = clamp(lmsNeutral / max(lmsEstimate, float3(1.0e-4, 1.0e-4, 1.0e-4)),
                               0.5, 2.0);
        tex2Dstore(FA_WBStorage, int2(3, 0), float4(awbGain, 0.0));
    }
}

[numthreads(8, 8, 1)]
void FA_GamutLutFillCS(uint3 id : SV_DispatchThreadID)
{
    if (id.x >= FA_GLUT_SIZE || id.y >= FA_GLUT_SIZE)
        return;
    if (tex2Dfetch(FA_StateStorage, int2(2, 0)).w > 0.5)
        return;
    float hue = -FA_PI + ((float)id.x + 0.5) * (FA_TWO_PI / (float)FA_GLUT_SIZE);
    float L = saturate(((float)id.y + 0.5) / (float)FA_GLUT_SIZE);
    float Cmax = FA_CmaxExact(L, hue);
    if (Cmax > 1.0e-6)
    {
        float ch = cos(hue);
        float sh = sin(hue);
        float3 rgb = FA_LinearFromOklab(float3(L, Cmax * ch, Cmax * sh));
        if (min(rgb.r, min(rgb.g, rgb.b)) < -1.0e-4 || max(rgb.r, max(rgb.g, rgb.b)) > 1.0 + 1.0e-4)
        {
            float lo = 0.0;
            float hi = Cmax;
            [loop]
            for (int it = 0; it < 24; ++it)
            {
                float mid = 0.5 * (lo + hi);
                float3 rgbM = FA_LinearFromOklab(float3(L, mid * ch, mid * sh));
                if (min(rgbM.r, min(rgbM.g, rgbM.b)) >= -1.0e-6 && max(rgbM.r, max(rgbM.g, rgbM.b)) <= 1.0 + 1.0e-6)
                    lo = mid;
                else
                    hi = mid;
            }
            Cmax = lo;
        }
    }
    tex2Dstore(FA_GamutLutStorage, int2(id.x, id.y), float4(saturate(Cmax), 0.0, 0.0, 0.0));
}

float FA_GamutCmax(float L, float hue)
{
    hue = FA_Finite1(hue) ? hue : 0.0;
    L = FA_Finite1(L) ? saturate(L) : 0.0;
    return tex2D(FA_GamutLutSampler, float2((hue + FA_PI) / FA_TWO_PI, L)).r;
}

float4 FA_OutputPS(float4 position : SV_Position, float2 texcoord : TEXCOORD0) : SV_Target
{
    float4 originalEncoded = tex2D(FA_BackBufferSampler, texcoord);
    float3 src = FA_Sanitize(FA_Decode(originalEncoded.rgb));

    float3 awbGain = tex2Dfetch(FA_WBSampler, int2(3, 0)).rgb;
    float3 ctRow0 = tex2Dfetch(FA_WBSampler, int2(0, 0)).rgb;
    float3 ctRow1 = tex2Dfetch(FA_WBSampler, int2(1, 0)).rgb;
    float3 ctRow2 = tex2Dfetch(FA_WBSampler, int2(2, 0)).rgb;
    float3 toneInput = src;
    if (AutoWhiteBalance)
    {
        float3 corrected = FA_WhiteBalance(src, awbGain);
        float srcMax = max(src.r, max(src.g, src.b));
        float correctedMax = max(corrected.r, max(corrected.g, corrected.b));
        float roll = min(1.0 - smoothstep(0.80, 0.97, srcMax),
                         1.0 - smoothstep(0.985, 1.10, correctedMax));
        roll = min(roll, smoothstep(0.0, 0.02, min(src.r, min(src.g, src.b))));
        float3 mixed = src + (corrected - src) * roll;
        float3 tHi = saturate((1.0 - src) / max(mixed - src, 1.0e-6));
        float3 tLo = saturate(src / max(src - mixed, 1.0e-6));
        float3 tC = float3(1.0, 1.0, 1.0);
        tC = (mixed > 1.0 + 1.0e-6) ? tHi : tC;
        tC = (mixed < -1.0e-6) ? tLo : tC;
        float t = min(tC.r, min(tC.g, tC.b));
        toneInput = max(src + (mixed - src) * t, 0.0);
    }

    toneInput = float3(dot(ctRow0, toneInput), dot(ctRow1, toneInput), dot(ctRow2, toneInput));

    float gainEV = tex2Dfetch(FA_StateSampler, int2(2, 0)).z;
    if (!FA_Finite1(gainEV)) gainEV = 0.0;
    gainEV = clamp(gainEV, FA_GAIN_EV_MIN, FA_LOG_MAX);

    float3 encoded;
    if (AgX)
    {
        float3 recIn = clamp(FA_Inset(FA_Rec2020(toneInput)), 0.0, 1.0);
        float3 curvedRec = float3(FA_LUTFetch(recIn.r, gainEV),
                                  FA_LUTFetch(recIn.g, gainEV),
                                  FA_LUTFetch(recIn.b, gainEV));
        float3 curved = clamp(max(FA_FromRec2020(FA_Outset(curvedRec)), 0.0), 0.0, 1.0);

        float3 inLab = FA_OklabFromLinear(toneInput);
        float inputChroma = length(inLab.yz);
        float inputSaturation = inputChroma / max(inLab.x, FA_EPS_LUMA);

        float3 labOut = FA_OklabFromLinear(curved);
        float L = labOut.x;
        float a = labOut.y;
        float b = labOut.z;
        float C = length(float2(a, b));

        float chromaScale = min(1.0, inputSaturation * max(L, FA_EPS_LUMA) / max(C, FA_EPS_RATIO));
        a *= chromaScale;
        b *= chromaScale;
        C *= chromaScale;

        L = clamp(L, 0.0, 1.0);

        float3 outLinear;
        if (C > FA_EPS_RATIO)
        {
            float phi = atan2(b, a);
            float gate = smoothstep(0.0008, 0.004, inputChroma)
                       * smoothstep(0.004, 0.03, inputSaturation);
            if (gate > 0.0)
            {
                float3 iptIn = FA_IPTFromLab(inLab);
                float3 ipt0 = FA_IPTFromLab(float3(L, C * cos(phi), C * sin(phi)));
                float target = atan2(ipt0.z, ipt0.y)
                             + gate * FA_WrapAngle(atan2(iptIn.z, iptIn.y) - atan2(ipt0.z, ipt0.y));
                [unroll]
                for (int hu = 0; hu < 3; ++hu)
                {
                    float Cmax = FA_GamutCmax(L, phi);
                    float x = C / max(Cmax, FA_EPS_RATIO);
                    float Cp = FA_CompressiveRolloff(x, GamutRolloffStart) * Cmax;
                    float3 ipt = FA_IPTFromLab(float3(L, Cp * cos(phi), Cp * sin(phi)));
                    phi += clamp(FA_WrapAngle(target - atan2(ipt.z, ipt.y)), -0.6, 0.6);
                }
            }
            float Cmax = FA_GamutCmax(L, phi);
            float x = C / max(Cmax, FA_EPS_RATIO);
            float Cp = FA_CompressiveRolloff(x, GamutRolloffStart) * Cmax;
            outLinear = clamp(FA_LinearFromOklab(float3(L, Cp * cos(phi), Cp * sin(phi))), 0.0, 1.0);
        }
        else
        {
            outLinear = float3(L * L * L, L * L * L, L * L * L);
        }

        encoded = FA_Encode(clamp(outLinear, 0.0, 1.0));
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
    }
    else
    {
        float gain = exp2(gainEV);
        float3 balanced;
        if (gainEV > 0.0)
        {
            float boost = min(gain - 1.0, 2.5);
            float3 fade = 1.0 - saturate(toneInput);
            fade *= fade;
            balanced = toneInput * (1.0 + boost * fade);
        }
        else
        {
            balanced = toneInput * gain;
        }
        encoded = FA_Encode(clamp(max(balanced, 0.0), 0.0, 1.0));
    }
    encoded = min(FA_Sanitize(encoded), 1.0);
    return float4(encoded, originalEncoded.a);
}

technique FlexAgX
{
    pass FlexAgX_GamutLutPass
    {
        ComputeShader = FA_GamutLutFillCS;
        DispatchSizeX = (FA_GLUT_SIZE + 7) / 8;
        DispatchSizeY = (FA_GLUT_SIZE + 7) / 8;
        DispatchSizeZ = 1;
    }
    pass FlexAgX_StatsPass
    {
        ComputeShader = FA_StatsCS;
        DispatchSizeX = FA_AWB_GROUPS_X;
        DispatchSizeY = FA_AWB_GROUPS_Y;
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
    pass FlexAgX_OutputPass
    {
        VertexShader = FA_FullscreenVS;
        PixelShader = FA_OutputPS;
        VertexCount = 3;
    }
}
#endif
