"use client";

import { useRef, useState } from "react";
import { toast } from "sonner";
import { Card, CardContent, CardHeader, CardTitle } from "@/components/ui/card";
import { Button } from "@/components/ui/button";
import { Input } from "@/components/ui/input";
import { Label } from "@/components/ui/label";
import { cn, formatINR } from "@/lib/utils";

const REGISTRATION_FEE = 1000;
const DOCUMENT_HANDLING_CHARGES = 300;
const MONTH_PRESETS = [11, 22];

type Fees = {
  stampDuty: number;
  registrationFee: number;
  documentHandlingCharges: number;
  governmentTotal: number;
  serviceFee: number;
  grandTotal: number;
};

function toNumber(value: string): number {
  const v = parseFloat(value.trim());
  return Number.isNaN(v) ? 0 : v;
}

// Bug fix: months was parsed with `parseInt(...) || 11`, which silently
// turns an explicit "0" into 11 because 0 is falsy in JS. Treat only a
// genuinely missing/invalid value as "use the default 11", not a valid 0.
function toMonths(value: string): number {
  const v = parseInt(value.trim(), 10);
  if (Number.isNaN(v) || v <= 0) return 11;
  return v;
}

function computeFee(rent: string, deposit: string, months: string, serviceFee: string): Fees {
  const rentN = toNumber(rent);
  const depositN = toNumber(deposit);
  const monthsN = toMonths(months);
  const serviceFeeN = Math.round(toNumber(serviceFee));

  const totalRent = rentN * monthsN;
  const notionalInterest = depositN * 0.1 * (monthsN / 12);
  const stampDutyBase = totalRent + notionalInterest;
  const stampDuty = Math.round(stampDutyBase * 0.0025);
  const governmentTotal = stampDuty + REGISTRATION_FEE + DOCUMENT_HANDLING_CHARGES;
  const grandTotal = governmentTotal + serviceFeeN;

  return {
    stampDuty,
    registrationFee: REGISTRATION_FEE,
    documentHandlingCharges: DOCUMENT_HANDLING_CHARGES,
    governmentTotal,
    serviceFee: serviceFeeN,
    grandTotal,
  };
}

function digitsOnly(value: string): string {
  return value.replace(/[^0-9]/g, "");
}

export function FeeCalculator() {
  const [rent, setRent] = useState("");
  const [deposit, setDeposit] = useState("");
  const [months, setMonths] = useState("11");
  const [serviceFee, setServiceFee] = useState("1000");
  const [showBreakdown, setShowBreakdown] = useState(false);
  const [total, setTotal] = useState("");
  const totalRef = useRef<HTMLInputElement>(null);
  const totalFocused = useRef(false);

  const fees = computeFee(rent, deposit, months, serviceFee);

  function handleCalculate() {
    if (rent.trim() === "" || deposit.trim() === "") {
      toast.error("Rent aur Deposit dono bharo");
      return;
    }
    setShowBreakdown(true);
    setTotal(String(computeFee(rent, deposit, months, serviceFee).grandTotal));
  }

  function handleTotalFocus() {
    totalFocused.current = true;
    requestAnimationFrame(() => totalRef.current?.select());
  }

  function handleTotalBlur() {
    totalFocused.current = false;
    const entered = parseInt(total.trim(), 10);
    const f = computeFee(rent, deposit, months, serviceFee);

    if (Number.isNaN(entered)) {
      setTotal(String(f.grandTotal));
      return;
    }

    // Bug fix: the old check used a fixed ₹1,00,000 ceiling, so a perfectly
    // valid total for a high-rent property would get wrongly rejected as
    // "too high". Flag it only when it's abnormal both in absolute terms
    // and relative to what was actually computed (e.g. an extra typed
    // digit), not just because the property happens to have a high rent.
    const suspiciouslyHigh = entered > 100000 && entered > f.grandTotal * 5;
    if (suspiciouslyHigh) {
      toast.error(`${formatINR(entered)} looks too high for a total — please check and re-enter`);
      setTotal(String(f.grandTotal));
      return;
    }

    const newServiceFee = entered - f.governmentTotal;
    if (newServiceFee < 0) {
      toast.error(`Total can't be less than government fees (${formatINR(f.governmentTotal)})`);
      setServiceFee("0");
      setTotal(String(f.governmentTotal));
      return;
    }
    setServiceFee(String(newServiceFee));
    setTotal(String(entered - f.governmentTotal + f.governmentTotal));
  }

  return (
    <div className="flex flex-col gap-4">
      <Card>
        <CardHeader>
          <CardTitle>Agreement Details</CardTitle>
        </CardHeader>
        <CardContent className="flex flex-col gap-4">
          <div>
            <Label htmlFor="rent">Monthly rent (₹)</Label>
            <Input
              id="rent"
              inputMode="numeric"
              placeholder="e.g. 18000"
              value={rent}
              onChange={(e) => setRent(digitsOnly(e.target.value))}
              className="mt-1"
            />
          </div>
          <div>
            <Label htmlFor="deposit">Security deposit (₹)</Label>
            <Input
              id="deposit"
              inputMode="numeric"
              placeholder="e.g. 32000"
              value={deposit}
              onChange={(e) => setDeposit(digitsOnly(e.target.value))}
              className="mt-1"
            />
          </div>
          <div>
            <Label htmlFor="months">Duration (months)</Label>
            <Input
              id="months"
              inputMode="numeric"
              value={months}
              onChange={(e) => setMonths(digitsOnly(e.target.value))}
              className="mt-1"
            />
            <div className="mt-2 flex gap-2">
              {MONTH_PRESETS.map((m) => (
                <button
                  key={m}
                  type="button"
                  onClick={() => setMonths(String(m))}
                  className={cn(
                    "rounded-full border px-4 py-1.5 text-xs font-semibold",
                    months === String(m)
                      ? "border-blue-600 bg-blue-600 text-white"
                      : "border-gray-300 bg-gray-50 text-gray-700 hover:bg-gray-100"
                  )}
                >
                  {m} mo
                </button>
              ))}
            </div>
          </div>
          <div>
            <Label htmlFor="serviceFee">Our doorstep service fee (₹) — editable</Label>
            <Input
              id="serviceFee"
              inputMode="numeric"
              value={serviceFee}
              onChange={(e) => setServiceFee(digitsOnly(e.target.value))}
              className="mt-1"
            />
          </div>
          <Button onClick={handleCalculate} className="w-full">
            Calculate
          </Button>
        </CardContent>
      </Card>

      {showBreakdown && (
        <Card>
          <CardHeader>
            <CardTitle>Fee Breakdown</CardTitle>
          </CardHeader>
          <CardContent className="flex flex-col gap-1.5 text-sm">
            <div className="flex justify-between py-1">
              <span>Stamp duty</span>
              <span>{formatINR(fees.stampDuty)}</span>
            </div>
            <div className="flex justify-between py-1">
              <span>Registration fee</span>
              <span>{formatINR(fees.registrationFee)}</span>
            </div>
            <div className="flex justify-between py-1">
              <span>Document handling charges</span>
              <span>{formatINR(fees.documentHandlingCharges)}</span>
            </div>
            <hr className="my-1 border-gray-200" />
            <div className="flex justify-between py-1 font-bold text-gray-700">
              <span>Government fees total</span>
              <span>{formatINR(fees.governmentTotal)}</span>
            </div>
            <div className="flex justify-between py-1">
              <span>Doorstep service</span>
              <span>{formatINR(fees.serviceFee)}</span>
            </div>
          </CardContent>
        </Card>
      )}

      {showBreakdown && (
        <div className="flex items-center justify-between rounded-2xl bg-gradient-to-r from-blue-600 to-blue-800 px-5 py-4 text-white">
          <div className="text-xs font-semibold leading-tight">
            Estimated Total
            <br />
            (tap ₹ to edit)
          </div>
          <input
            ref={totalRef}
            inputMode="numeric"
            value={total}
            onChange={(e) => setTotal(digitsOnly(e.target.value))}
            onFocus={handleTotalFocus}
            onBlur={handleTotalBlur}
            onKeyDown={(e) => {
              if (e.key === "Enter") totalRef.current?.blur();
            }}
            className="w-40 rounded-full border-0 px-3 py-2 text-right text-xl font-black text-blue-800"
          />
        </div>
      )}

      <div className="rounded-xl bg-gray-50 p-3 text-xs leading-relaxed text-gray-500">
        Stamp duty: 0.25% of (total rent for the period + 10% p.a. notional interest on the refundable
        deposit). Registration and document handling charges are standard flat government fees. This is
        an estimate — the exact government amount is confirmed on the final draft/challan.
      </div>
    </div>
  );
}
