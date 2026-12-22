import { serve } from "https://deno.land/std@0.168.0/http/server.ts"
import { createClient } from 'https://esm.sh/@supabase/supabase-js@2'

const corsHeaders = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type',
}

serve(async (req) => {
  if (req.method === 'OPTIONS') {
    return new Response('ok', { headers: corsHeaders })
  }

  try {
    const { phone, otp, name, isSignUp } = await req.json()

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

    // ── Compare against our own stored OTP directly ───────────────
    const { data: otpRecord, error } = await supabase
      .from('otp_codes')
      .select()
      .eq('phone', formattedPhone)
      .eq('otp', otp)
      .gt('expires_at', new Date().toISOString())
      .maybeSingle()

    if (!otpRecord || error) {
      return new Response(
        JSON.stringify({ success: false, error: 'Invalid or expired OTP. Please try again.' }),
        { status: 400, headers: { ...corsHeaders, 'Content-Type': 'application/json' } }
      )
    }

    await supabase.from('otp_codes').delete().eq('phone', formattedPhone)
    const phoneWithPlus = '+' + formattedPhone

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

    let userId: string | null = null

    if (existingUserRow) {
      userId = existingUserRow.id
    } else {
      const { data: newUser, error: createError } =
        await supabase.auth.admin.createUser({
          phone: phoneWithPlus,
          phone_confirm: true,
        })

      if (createError) {
        if (createError.code === 'phone_exists' || createError.status === 422) {
          let page = 1
          let found: any = null
          while (!found) {
            const { data: usersPage, error: listError } =
              await supabase.auth.admin.listUsers({ page, perPage: 1000 })
            if (listError || !usersPage || usersPage.users.length === 0) break
            found = usersPage.users.find((u: any) => u.phone === phoneWithPlus)
            if (usersPage.users.length < 1000) break
            page++
            if (page > 20) break
          }
          if (found) {
            userId = found.id
          } else {
            return new Response(
              JSON.stringify({ success: false, error: 'Account exists but could not be located.' }),
              { status: 400, headers: { ...corsHeaders, 'Content-Type': 'application/json' } }
            )
          }
        } else {
          throw createError
        }
      } else {
        userId = newUser.user?.id ?? null
      }

      if (userId) {
        const { data: checkRow } = await supabase
          .from('users')
          .select('id')
          .eq('id', userId)
          .maybeSingle()

        if (!checkRow) {
          await supabase.from('users').insert({
            id: userId,
            phone_number: phoneWithPlus,
            display_name: (name && name.trim().length > 0) ? name.trim() : 'MHU User',
            wallet_balance: 0.0,
            user_type: 'user',
            account_number:
              '80' + userId.substring(0, 8).replace(/[^0-9]/g, '0'),
          })
        }
      }
    }

    if (!userId) {
      return new Response(
        JSON.stringify({ success: false, error: 'Failed to resolve user.' }),
        { status: 400, headers: { ...corsHeaders, 'Content-Type': 'application/json' } }
      )
    }

    const tempPassword = crypto.randomUUID()

    const { error: pwError } = await supabase.auth.admin.updateUserById(
      userId,
      { password: tempPassword }
    )

    if (pwError) {
      console.error('Password set error:', JSON.stringify(pwError))
      throw pwError
    }

    return new Response(
      JSON.stringify({
        success: true,
        userId,
        phone: phoneWithPlus,
        tempPassword,
      }),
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
