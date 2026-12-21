import starlight from '@astrojs/starlight';
import { defineConfig } from 'astro/config';
import starlightLinksValidator from 'starlight-links-validator';

const description =
  'Castline runs sdlc-foundry on a server you own: approved work is built, checked and delivered around the clock, and people step in only to decide.';

export default defineConfig({
  site: 'https://ika100.github.io',
  base: '/castline-gitops',
  trailingSlash: 'always',
  integrations: [
    starlight({
      title: 'Castline',
      description,
      logo: { src: './src/assets/logo.svg' },
      favicon: '/favicon.svg',
      social: [{ icon: 'github', label: 'GitHub', href: 'https://github.com/ika100/castline-gitops' }],
      // fonts are bundled with the site (no font CDN): no request leaves for a third party
      customCss: ['@fontsource-variable/inter', '@fontsource-variable/jetbrains-mono', './src/styles/custom.css'],
      expressiveCode: {
        themes: ['github-dark-default', 'github-light'],
        styleOverrides: {
          borderRadius: '0.75rem',
          codeFontFamily: 'var(--sl-font-mono)',
          uiFontFamily: 'var(--sl-font)',
          codeBackground: 'var(--code-bg)',
          codeForeground: 'var(--code-fg)',
        },
      },
      editLink: { baseUrl: 'https://github.com/ika100/castline-gitops/edit/main/site/' },
      // the header links the sibling site (sdlc-foundry); the footer carries Impressum and privacy on every page
      components: { Footer: './src/components/Footer.astro', SocialIcons: './src/components/SocialIcons.astro' },
      lastUpdated: false,
      pagination: true,
      head: [
        { tag: 'meta', attrs: { name: 'theme-color', content: '#b4530a' } },
        { tag: 'meta', attrs: { property: 'og:type', content: 'website' } },
        // a picture of the docs opens full size in a new tab
        {
          tag: 'script',
          content:
            "document.addEventListener('click',e=>{const i=e.target.closest('.sl-markdown-content img[src*=\"/img/\"]');"
            + "if(i&&!i.closest('a')){window.open(i.currentSrc||i.src,'_blank','noopener');}});",
        },
      ],
      plugins: [starlightLinksValidator({ errorOnRelativeLinks: false, errorOnInvalidHashes: false })],
      sidebar: [
        { label: 'Vision', link: '/vision/' },
        { label: 'Repositories', link: '/repositories/' },
        {
          label: 'Legal',
          items: [
            { label: 'Impressum / Legal notice', slug: 'legal/imprint' },
            { label: 'Datenschutz / Privacy', slug: 'legal/privacy' },
          ],
        },
      ],
    }),
  ],
});
