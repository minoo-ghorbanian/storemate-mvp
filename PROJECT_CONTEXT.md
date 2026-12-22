# StoreMate — Project Context

## Product
Persian RTL B2B grocery procurement and store management platform for inexperienced grocery store owners.

## University Assessment
Demonstrate the complete working workflow in a 3–5 minute video:

Catalogue → Cart → Checkout → Confirmed Order → Admin

Additional deliverables:
- Deployed website
- Version control history
- Deployed testing evidence

## Technology Stack
- Vanilla HTML, CSS and JavaScript
- Single-file frontend: index.html
- Supabase PostgreSQL
- Supabase Authentication
- GitHub
- Netlify

## Deployment
https://storemate-mvp.netlify.app/

## Database
- products
- orders
- order_items
- Server-managed administrator roles
- Row Level Security
- is_admin() RPC
- Order placement RPC: verify exact contract against schema.sql

## Current Implementation
- Original store management prototype
- Supabase client integration
- Buyer and administrator login
- Read-only live wholesale catalogue
- Loading and error states

Actual deployed test results must be verified separately.

## Remaining Work
1. Professional UI/UX redesign
2. Product catalogue presentation
3. Shopping cart
4. Checkout
5. Database-backed order confirmation
6. Secure admin order management
7. End-to-end deployed testing
8. Final demo video

## Development Rules
- Preserve existing working features.
- Maintain Persian RTL.
- No unnecessary frameworks.
- No new features outside the assessment scope.
- No real payment gateway.
- Never expose secret keys or passwords.
- Never disable RLS to solve integration problems.
- Always return complete updated files.
- Document actual test results honestly.
- Provide meaningful Git commit messages.
