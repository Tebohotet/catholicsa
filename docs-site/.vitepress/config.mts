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
        ],
      },
      {
        text: 'Your Account',
        items: [
          { text: 'Your profile', link: '/account/profile' },
          { text: 'Privacy & sharing', link: '/account/privacy' },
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
