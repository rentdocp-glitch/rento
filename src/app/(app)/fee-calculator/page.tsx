import { FeeCalculator } from "@/components/features/fee-calculator/fee-calculator";

export const dynamic = "force-dynamic";

export default function FeeCalculatorPage() {
  return (
    <div className="mx-auto max-w-lg p-4 md:p-6">
      <div className="mb-4">
        <h1 className="text-lg font-semibold">Fee Calculator</h1>
        <p className="text-sm text-gray-500">
          Rent agreement ke liye stamp duty, registration aur doorstep service fee ka estimate nikalein.
        </p>
      </div>
      <FeeCalculator />
    </div>
  );
}
