import { defineConfig } from 'vitepress'

export default defineConfig({
  title: 'CatholicSA Developer',
  description: 'Technical reference for the CatholicSA app - architecture, design/brand guidelines, API integrations, and project setup.',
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
      { text: 'Overview', link: '/overview/architecture' },
      { text: 'Features', link: '/features/map' },
      { text: 'Design', link: '/design/brand-and-logo' },
      { text: 'API Integrations', link: '/integrations/overview' },
      { text: 'Project Setup', link: '/setup/firebase-project-setup' },
      { text: 'Contributing', link: '/contributing/workflow' },
      { text: 'User Docs', link: 'https://docs.catholicsa.co.za' },
    ],

    sidebar: [
      {
        text: 'Overview',
        items: [
          { text: 'Architecture', link: '/overview/architecture' },
          { text: 'Environments (production vs staging)', link: '/overview/environments' },
        ],
      },
      {
        // First entry, 2026-12-25 (Map) - the start of documenting
        // individual app features/screens in depth, separate from the
        // broad app-wide topics under Overview.
        text: 'Features',
        items: [
          { text: 'Map (Find a Church)', link: '/features/map' },
          { text: 'Browse (Province → Diocese → Parish → Church)', link: '/features/browse' },
          { text: 'Readings', link: '/features/readings' },
          { text: 'Hymns', link: '/features/hymns' },
          { text: 'Chat', link: '/features/chat' },
          { text: 'Account', link: '/features/account' },
        ],
      },
      {
        text: 'Design',
        items: [
          { text: 'Brand & logo', link: '/design/brand-and-logo' },
          { text: 'Colors & type', link: '/design/colors-and-type' },
          { text: 'Page standard (cross-app)', link: '/design/page-standard' },
        ],
      },
      {
        text: 'API Integrations',
        items: [
          { text: 'Overview', link: '/integrations/overview' },
          { text: 'PayFast (payments)', link: '/integrations/payfast' },
          { text: 'Geoapify (routing)', link: '/integrations/geoapify' },
          { text: 'Chat (efunda_chat)', link: '/integrations/chat' },
          { text: 'Bible & readings sync', link: '/integrations/bible-sync' },
          { text: 'eFundaHR (people who are paid)', link: '/integrations/efundahr' },
        ],
      },
      {
        text: 'Project Setup',
        items: [
          { text: 'New Firebase project checklist', link: '/setup/firebase-project-setup' },
        ],
      },
      {
        text: 'Contributing',
        items: [
          { text: 'Branch & PR workflow', link: '/contributing/workflow' },
          { text: 'Status files (PROGRESS.md / PROJECT_STATUS.md)', link: '/contributing/status-files' },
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
      message: 'Internal technical reference - written for whoever is working on this app next, human or bot.',
      copyright: 'CatholicSA',
    },

    outline: {
      level: [2, 3],
    },
  },
})
