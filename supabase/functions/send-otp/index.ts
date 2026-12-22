import { serve } from "https://deno.land/std@0.168.0/http/server.ts"
import { createClient } from 'https://esm.sh/@supabase/supabase-js@2'

const corsHeaders = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type',
}

function generateOtp(): string {
  return Math.floor(100000 + Math.random() * 900000).toString()
}

serve(async (req) => {
  if (req.method === 'OPTIONS') {
    return new Response('ok', { headers: corsHeaders })
  }

  try {
    const { phone, isSignUp } = await req.json()

    let formattedPhone = phone
    if (phone.startsWith('0')) {
      formattedPhone = '234' + phone.substring(1)
    } else if (phone.startsWith('+')) {
      formattedPhone = phone.substring(1)
    }

    const supabase = createClient(
      Deno.env.get('SUPABASE_URL') ?? '',
      Deno.env.get('SERVICE_ROLE_KEY') ?? ''
    )

    const phoneWithPlus = '+' + formattedPhone

    // ── Check account existence BEFORE sending SMS ────────────────
    const { data: existingUserRow } = await supabase
      .from('users')
      .select('id')
      .eq('phone_number', phoneWithPlus)
      .maybeSingle()

    if (isSignUp === true && existingUserRow) {
      return new Response(
        JSON.stringify({
          success: false,
          error: 'An account already exists for this phone number. Please login instead.',
        }),
        { status: 400, headers: { ...corsHeaders, 'Content-Type': 'application/json' } }
      )
    }

    if (isSignUp !== true && !existingUserRow) {
      return new Response(
        JSON.stringify({
          success: false,
          error: 'No account found for this phone number. Please sign up first.',
        }),
        { status: 400, headers: { ...corsHeaders, 'Content-Type': 'application/json' } }
      )
    }

    // ── Generate our own OTP (not relying on provider's system) ───
    const otpCode = generateOtp()

    // ── Send via Smsala ────────────────────────────────────────────
    const smsalaResponse = await fetch(
      'https://api2.smsala.com/SendSmsV2',
      {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify([
          {
            apiToken: Deno.env.get('SMSALA_API_TOKEN'),
            messageType: '1',
            messageEncoding: '1',
            destinationAddress: formattedPhone,
            sourceAddress: Deno.env.get('SMSALA_SENDER_ID') ?? 'MHU',
            messageText: `Your MHU verification code is ${otpCode}. Valid for 10 minutes.`,
            userReferenceId: `mhu_${Date.now()}`,
          },
        ]),
      }
    )

    const smsalaData = await smsalaResponse.json()
    console.log('Smsala response:', JSON.stringify(smsalaData))

    const result = Array.isArray(smsalaData) ? smsalaData[0] : smsalaData
    const isSuccess = result?.Status === 'Success' || result?.status === 'S'

    if (!isSuccess) {
      return new Response(
        JSON.stringify({
          success: false,
          error: result?.Remarks || result?.remarks || 'Failed to send OTP via Smsala',
        }),
        { status: 400, headers: { ...corsHeaders, 'Content-Type': 'application/json' } }
      )
    }

    // ── Store OUR generated OTP code directly ─────────────────────
    const { error: deleteError } = await supabase
      .from('otp_codes')
      .delete()
      .eq('phone', formattedPhone)

    if (deleteError) {
      console.error('Delete error:', JSON.stringify(deleteError))
    }

    const { data: insertData, error: insertError } = await supabase
      .from('otp_codes')
      .insert({
        phone: formattedPhone,
        otp: otpCode,
        expires_at: new Date(Date.now() + 10 * 60 * 1000).toISOString(),
      })
      .select()

    if (insertError) {
      console.error('Insert error:', JSON.stringify(insertError))
      return new Response(
        JSON.stringify({
          success: false,
          error: 'Failed to save OTP record: ' + insertError.message,
        }),
        { status: 400, headers: { ...corsHeaders, 'Content-Type': 'application/json' } }
      )
    }

    console.log('OTP saved successfully:', JSON.stringify(insertData))

    return new Response(
      JSON.stringify({ success: true, message: 'OTP sent successfully' }),
      { headers: { ...corsHeaders, 'Content-Type': 'application/json' } }
    )
  } catch (error) {
    console.error('Error:', error)
    return new Response(
      JSON.stringify({ success: false, error: error.message }),
      { status: 400, headers: { ...corsHeaders, 'Content-Type': 'application/json' } }
    )
  }
})
