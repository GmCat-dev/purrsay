// Color themes: GmCat's official day and night palettes, under plain color names.
// Each: bg, card, soft (fill), ink (text), accent; muted and line are mixed from these when not given.
const THEMES = {
  gmcat:   {name: 'GmCat Purple', day: {bg: '#E2E2E2', card: '#F8F8F8', soft: '#ECEAF3', ink: '#402E4D', muted: '#5A4866', accent: '#402E4D'},
                                  night: {bg: '#17131D', card: '#221C2B', soft: '#2C2336', ink: '#EFEAF6', muted: '#AAA0BB', accent: '#B8BFF0'}},
  moon:    {name: 'Moonlight',    day: {bg: '#DFE0EA', card: '#F2F2F7', soft: '#CFD1DF', ink: '#1C1C2C', accent: '#4B4E72'},
                                  night: {bg: '#12101C', card: '#28293E', soft: '#1D1D2E', ink: '#E3E4EE', accent: '#969AB0'}},
  honey:   {name: 'Honey',        day: {bg: '#FBE8CC', card: '#FFF6EA', soft: '#F6D9AC', ink: '#3A2414', accent: '#147CB0'},
                                  night: {bg: '#2A1C12', card: '#3A2818', soft: '#322216', ink: '#FBE8CC', accent: '#FCBC60'}},
  toffee:  {name: 'Toffee',       day: {bg: '#F7E3CF', card: '#FDF6F1', soft: '#EFD2B4', ink: '#3C1838', accent: '#AD622B'},
                                  night: {bg: '#2A1A22', card: '#3A2530', soft: '#321F29', ink: '#FCEFE4', accent: '#F0B474'}},
  blossom: {name: 'Blossom',      day: {bg: '#FDE9EF', card: '#FFFAFC', soft: '#F7D6E0', ink: '#3C1840', accent: '#D33A64'},
                                  night: {bg: '#2A1B2C', card: '#3A2840', soft: '#322236', ink: '#FDEEF3', accent: '#FCA0B4'}},
  sky:     {name: 'Sky',          day: {bg: '#E9F3FF', card: '#F8FBFF', soft: '#CFE2FB', ink: '#1B2A40', accent: '#3A74C9'},
                                  night: {bg: '#101A2B', card: '#1A2740', soft: '#152135', ink: '#E9F3FF', accent: '#8FBAF2'}},
  mint:    {name: 'Mint',         day: {bg: '#E8F4EF', card: '#F6FBF8', soft: '#D3EADF', ink: '#173126', accent: '#257A58'},
                                  night: {bg: '#102119', card: '#183126', soft: '#142A20', ink: '#E3F3EA', accent: '#BCE8A4'}},
  meadow:  {name: 'Meadow',       day: {bg: '#E2F5E0', card: '#FBFFF4', soft: '#CDEBC7', ink: '#1D2A14', accent: '#C0243C'},
                                  night: {bg: '#0F2416', card: '#173521', soft: '#132C1B', ink: '#EAF8E4', accent: '#FCD828'}},
  stone:   {name: 'Stone',        day: {bg: '#E4E5EA', card: '#F6F6F8', soft: '#D3D4DC', ink: '#38183C', accent: '#5F6383'},
                                  night: {bg: '#1E1E24', card: '#2C2C34', soft: '#25252C', ink: '#ECECF0', accent: '#B0B8D4'}},
  contrast:{name: 'High contrast', day: {bg: '#FFFFFF', card: '#FFFFFF', soft: '#F0F0F0', ink: '#000000', muted: '#222222', accent: '#000000', line: '#000000'},
                                  night: {bg: '#000000', card: '#000000', soft: '#161616', ink: '#FFFFFF', muted: '#E6E6E6', accent: '#FFE14D', line: '#FFFFFF'}},
};
function themeVars(id, mode) {
  const t = (THEMES[id] || THEMES.gmcat)[mode];
  const lightAccent = mode === 'night';
  return {
    '--bg': t.bg, '--card': t.card, '--soft': t.soft, '--ink': t.ink, '--accent': t.accent,
    '--muted': t.muted || `color-mix(in srgb, ${t.ink} ${mode === 'day' ? 78 : 66}%, ${t.card})`,
    '--line': t.line || `color-mix(in srgb, ${t.ink} 16%, ${t.card})`,
    '--accent-ink': lightAccent ? t.bg : '#FFFFFF',
    '--shadow': mode === 'night' ? `color-mix(in srgb, ${t.bg} 55%, #000)` : `color-mix(in srgb, ${t.accent} 35%, ${t.bg})`,
  };
}
