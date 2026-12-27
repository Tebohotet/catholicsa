import { defineConfig } from 'vitepress'

export default defineConfig({
  title: 'CatholicSA Docs',
  description: 'How to use the CatholicSA app - signing in, your profile, finding your way around, and parish admin tools.',
  lang: 'en',
  cleanUrls: true,
  lastUpdated: true,

  head: [
    ['link', { rel: 'icon', type: 'image/svg+xml', href: '/favicon.svg' }],
  ],

  themeConfig: {
    logo: { light: '/logo-light.svg', dark: '/logo-dark.svg' },
    siteTitle: false,

    nav: [
      { text: 'Getting Started', link: '/getting-started/signing-in' },
      { text: 'App Features', link: '/features/map' },
      { text: 'Your Account', link: '/account/profile' },
      { text: 'Parish Admins', link: '/admin/becoming-an-admin' },
      { text: 'Security & Audit Log', link: '/security/sign-in-log' },
      { text: 'Developer Docs', link: 'https://developer.catholicsa.co.za' },
    ],

    sidebar: [
      {
        text: 'Getting Started',
        items: [
          { text: 'Signing in', link: '/getting-started/signing-in' },
          { text: 'Finding your way around', link: '/getting-started/finding-your-way-around' },
          { text: 'About this app', link: '/getting-started/about' },
        ],
      },
      // 2026-12-25, "every page should have real documentation on the
      // side" round (project owner's own voice note) - one plain-language
      // article per tab/screen, matching what that same page's in-app
      // Help rail now shows inline (see lib/widgets/page_help_content.dart's
      // *HelpSummary constants and *HelpDocsUrl links) - these two are
      // meant to agree, not just both happen to be true. Six to start
      // with (the same six the developer-site already documents, for
      // contributors, in technical detail); the rest of the app follows
      // in a later pass.
      {
        text: 'App Features',
        items: [
          { text: 'Find a Church (Map)', link: '/features/map' },
          { text: 'Browse', link: '/features/browse' },
          { text: 'Readings', link: '/features/readings' },
          { text: 'Hymns', link: '/features/hymns' },
          { text: 'Chat', link: '/features/chat' },
          { text: 'Account', link: '/features/account' },
          { text: 'Bible', link: '/features/bible' },
          { text: 'Events', link: '/features/events' },
          { text: 'Know Your Stuff', link: '/features/know-your-stuff' },
          { text: 'Search', link: '/features/search' },
          { text: 'Shop', link: '/features/shop' },
          { text: 'Priest & member profiles', link: '/features/profiles' },
          { text: 'Getting paid (eFundaHR)', link: '/features/efundahr' },
        ],
      },
      {
        text: 'Your Account',
        items: [
          { text: 'Your profile', link: '/account/profile' },
          { text: 'Privacy & sharing', link: '/account/privacy' },
          { text: 'Settings', link: '/account/settings' },
        ],
      },
      {
        text: 'For Parish Admins',
        items: [
          { text: 'Becoming an admin', link: '/admin/becoming-an-admin' },
          { text: 'Adding a church', link: '/admin/adding-a-church' },
          { text: 'GPS location & photos', link: '/admin/gps-and-photos' },
          { text: 'Mass times & events', link: '/admin/mass-times-and-events' },
          { text: 'Your church on the Map tab', link: '/admin/church-on-the-map' },
          { text: 'Hiding a church while you check it', link: '/admin/hiding-a-church' },
          { text: 'Verifying a church', link: '/admin/verifying-a-church' },
          { text: 'People who are paid', link: '/admin/paid-people' },
        ],
      },
      {
        text: 'Security & Audit Log',
        items: [
          { text: 'The sign-in log', link: '/security/sign-in-log' },
          { text: 'Active sessions', link: '/security/active-sessions' },
          { text: 'Roles & permissions, province to church', link: '/security/roles-and-permissions' },
        ],
      },
    ],

    search: {
      provider: 'local',
    },

    socialLinks: [
      { icon: 'github', link: 'https://github.com/Tebohotet/catholicsa' },
    ],

    footer: {
      message: 'This guide only covers things that already work in the app today - nothing here is a promise of a future feature.',
      copyright: 'CatholicSA',
    },

    outline: {
      level: [2, 3],
    },
  },
})
