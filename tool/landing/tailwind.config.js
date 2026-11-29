// Tailwind CSS v3 config for the landing page (docs/index.html).
// Rebuild with tool/build_landing.sh after changing classes in the page.
module.exports = {
  content: ['docs/index.html'],
  darkMode: 'media',
  theme: {
    extend: {
      colors: {
        paper: '#F6F5F1',
        ink: '#151513',
        muted: '#6E6B63',
        line: '#E4E1D8',
        marker: '#FFD84D',
        night: '#10100F',
        night2: '#1A1A18',
        nightline: '#2C2B27',
        fog: '#EDEBE4',
        fogmuted: '#A8A49A',
      },
      fontFamily: {
        sans: ['Inter', 'ui-sans-serif', 'system-ui', '-apple-system', 'Segoe UI', 'Roboto', 'sans-serif'],
      },
    },
  },
};
