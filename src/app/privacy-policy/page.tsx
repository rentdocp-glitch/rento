import type { Metadata } from "next";

export const metadata: Metadata = {
  title: "Privacy Policy — RENTO CRM",
  description:
    "Privacy Policy for RENTO CRM, the internal customer and agreement management system used by Doorstep Rent Agreement Service, Pune.",
};

export default function PrivacyPolicyPage() {
  return (
    <main className="mx-auto flex min-h-screen w-full max-w-3xl flex-col gap-6 px-4 py-10 text-slate-800">
      <div>
        <h1 className="text-2xl font-bold text-slate-900">Privacy Policy</h1>
        <p className="mt-1 text-sm text-slate-500">RENTO CRM — Last updated: December 2026</p>
      </div>

      <p>
        RENTO CRM (&quot;the App&quot;) is an internal business management system built and
        operated by <strong>Doorstep Rent Agreement Service, Pune</strong>, for the sole purpose
        of managing our own customers, rent agreements, documents, and payments. The App is used
        only by our authorised staff members (&quot;Staff Users&quot;) and is not publicly
        available for general download or use by the public.
      </p>

      <section className="flex flex-col gap-2">
        <h2 className="text-lg font-semibold text-slate-900">1. Who this policy applies to</h2>
        <p>
          This policy applies to Staff Users who log in to RENTO CRM, and to the customers whose
          rent-agreement-related information is recorded in the App by our staff in the course of
          providing doorstep rent agreement services.
        </p>
      </section>

      <section className="flex flex-col gap-2">
        <h2 className="text-lg font-semibold text-slate-900">2. Information we collect</h2>
        <ul className="ml-5 list-disc space-y-1">
          <li>Staff account information: name, email address, role, and login activity.</li>
          <li>
            Customer information entered by staff: name, contact number, address, and rent
            agreement details (property address, rent amount, duration, etc.).
          </li>
          <li>
            Identity and property documents uploaded for agreement processing: Aadhaar card, PAN
            card, property ownership documents, and the signed/registered rent agreement itself.
          </li>
          <li>Payment and collection records related to our services.</li>
        </ul>
      </section>

      <section className="flex flex-col gap-2">
        <h2 className="text-lg font-semibold text-slate-900">3. How we use this information</h2>
        <p>
          Information in RENTO CRM is used only to prepare, track, and renew rent agreements for
          our customers, to manage staff tasks and collections, and to contact customers regarding
          their agreements and renewals. We do not sell or rent this information to third parties.
        </p>
      </section>

      <section className="flex flex-col gap-2">
        <h2 className="text-lg font-semibold text-slate-900">4. Storage and security</h2>
        <p>
          Data is stored on Supabase (a secured, access-controlled database and file storage
          service). Identity documents are stored in a private storage bucket and are only
          accessible to logged-in, authorised Staff Users — never publicly. The App itself is
          hosted on Netlify over HTTPS.
        </p>
      </section>

      <section className="flex flex-col gap-2">
        <h2 className="text-lg font-semibold text-slate-900">5. Data sharing</h2>
        <p>
          We do not share customer or staff data with any third party, except where required to
          complete the rent agreement registration process itself (for example, submission to the
          Maharashtra Government&apos;s eFiling/registration systems as part of the service the
          customer has requested), or where required by law.
        </p>
      </section>

      <section className="flex flex-col gap-2">
        <h2 className="text-lg font-semibold text-slate-900">6. Your rights</h2>
        <p>
          Customers may request a copy of the information we hold about them, or request that it
          be corrected or deleted (subject to our legal obligation to retain agreement records),
          by contacting us using the details below.
        </p>
      </section>

      <section className="flex flex-col gap-2">
        <h2 className="text-lg font-semibold text-slate-900">7. Contact us</h2>
        <p>
          Doorstep Rent Agreement Service, Pune
          <br />
          WhatsApp: +91 93562 21329
          <br />
          Website: doorsteprentagreement.online
        </p>
      </section>
    </main>
  );
}
